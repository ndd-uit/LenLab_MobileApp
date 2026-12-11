import { Logger, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { setTimeout as pause } from 'node:timers/promises';

export interface GeminiTurn {
  remainingCalls: number;
  retried: boolean;
  model?: string;
}
export const newGeminiTurn = (): GeminiTurn => ({
  remainingCalls: 6,
  retried: false,
});
export const chatbotUnavailable =
  'Trợ lý LENLAB tạm thời chưa thể trả lời. Bạn thử lại hoặc chọn Trung tâm hỗ trợ nhé.';
const busy =
  'Trợ lý LENLAB đang bận. Bạn thử lại sau ít phút hoặc chọn Trung tâm hỗ trợ nhé.';
const defaults = [
  'gemini-3.5-flash-lite',
  'gemini-3.6-flash',
  'gemini-3.8-flash',
];

function failure(error: unknown) {
  const status =
    typeof (error as { status?: unknown })?.status === 'number'
      ? (error as { status: number }).status
      : undefined;
  const timeout =
    error instanceof Error &&
    ['TimeoutError', 'AbortError'].includes(error.name);
  const daily =
    status === 429 &&
    error instanceof Error &&
    /perday|per.day|daily/i.test(error.message);
  const recoverable =
    timeout ||
    (status != null && [408, 429, 500, 502, 503, 504].includes(status));
  const reason = timeout
    ? 'TIMEOUT'
    : daily
      ? 'DAILY_QUOTA'
      : status === 429
        ? 'QUOTA'
        : status === 503
          ? 'OVERLOADED'
          : status === 401 || status === 403
            ? 'AUTH'
            : status === 400
              ? 'INVALID_REQUEST'
              : status === 404
                ? 'MODEL_NOT_FOUND'
                : recoverable
                  ? 'TRANSIENT'
                  : 'UNKNOWN';
  return { status, timeout, daily, recoverable, reason };
}

function nextQuotaDay(now: number) {
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/Los_Angeles',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  });
  const today = formatter.format(now);
  let low = now,
    high = now + 26 * 3600000;
  // Google daily quota resets at Pacific midnight, including DST transitions.
  while (high - low > 1000) {
    const middle = Math.floor((low + high) / 2);
    if (formatter.format(middle) === today) low = middle;
    else high = middle;
  }
  return high;
}

/** One process owns the rolling call budgets. Counters include failed calls and retries. */
export class GeminiRecovery {
  private readonly logger = new Logger(GeminiRecovery.name);
  private readonly blockedUntil = new Map<string, number>();
  private readonly calls = new Map<string, number[]>();
  constructor(private readonly config: ConfigService) {}

  private models() {
    const primary =
      this.config.get<string>('GEMINI_MODEL')?.trim() ||
      'gemini-3.1-flash-lite';
    const configured =
      this.config.get<string>('GEMINI_FALLBACK_MODELS') ??
      this.config.get<string>('GEMINI_FALLBACK_MODEL');
    const fallback =
      configured === undefined
        ? defaults
        : configured === 'off'
          ? []
          : configured
              .split(',')
              .map((value) => value.trim())
              .filter(Boolean);
    return [...new Set([primary, ...fallback])].slice(0, 4);
  }

  private reserve(model: string) {
    const now = Date.now();
    const recent = (this.calls.get(model) ?? []).filter(
      (at) => at > now - 60000,
    );
    // Leave headroom under this project's 15-RPM Lite / 5-RPM Flash free quotas.
    const limit = model.includes('flash-lite') ? 12 : 4;
    this.calls.set(model, recent);
    if (recent.length >= limit) return false;
    recent.push(now);
    return true;
  }

  async run<T>(
    stage: 'plan' | 'answer',
    turn: GeminiTurn,
    deadline: number,
    call: (model: string, timeout: number) => Promise<T>,
  ): Promise<T> {
    const models = this.models();
    const startIndex = Math.max(0, turn.model ? models.indexOf(turn.model) : 0);
    let lastStatus: number | undefined;
    for (let index = startIndex; index < models.length; index++) {
      const model = models[index];
      if ((this.blockedUntil.get(model) ?? 0) > Date.now()) {
        lastStatus = 503;
        continue;
      }
      if (index > 0 && turn.model !== model)
        this.logger.log(
          JSON.stringify({
            event: 'gemini_fallback_used',
            stage,
            fallbackIndex: index,
          }),
        );
      while (turn.remainingCalls > 0 && deadline - Date.now() > 0) {
        if (!this.reserve(model)) {
          lastStatus = 429;
          break;
        }
        const started = Date.now();
        turn.remainingCalls--;
        try {
          const result = await call(
            model,
            Math.min(index === 0 ? 6000 : 12000, deadline - started),
          );
          this.blockedUntil.delete(model);
          turn.model = model;
          return result;
        } catch (error) {
          const issue = failure(error);
          lastStatus = issue.status;
          this.logger.warn(
            JSON.stringify({
              event: 'gemini_chat_failure',
              stage,
              model: /^gemini-[a-z0-9.-]{1,80}$/.test(model)
                ? model
                : 'custom-model',
              status: issue.status,
              reason: issue.reason,
              elapsedMs: Date.now() - started,
              remainingCalls: turn.remainingCalls,
            }),
          );
          if (!issue.recoverable)
            throw new ServiceUnavailableException(chatbotUnavailable);
          this.blockedUntil.set(
            model,
            issue.daily ? nextQuotaDay(Date.now()) : Date.now() + 60000,
          );
          const delay = 400 + Math.floor(Math.random() * 200);
          // Quota and timed-out calls switch model directly; no immediate quota retry.
          if (
            !issue.timeout &&
            issue.status !== 429 &&
            !turn.retried &&
            turn.remainingCalls >= 2 &&
            deadline - Date.now() > delay + 1500
          ) {
            turn.retried = true;
            await pause(delay);
            continue;
          }
          break;
        }
      }
      if (turn.remainingCalls <= 0 || deadline - Date.now() <= 0) break;
    }
    throw new ServiceUnavailableException(
      lastStatus === 429 || lastStatus === 503 ? busy : chatbotUnavailable,
    );
  }
}
