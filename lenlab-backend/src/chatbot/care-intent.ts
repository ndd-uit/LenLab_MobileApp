import { normalized } from './chatbot-context.js';
import { careFaq } from './guidance.js';

// Match a topic and an action together. A bare product name isn't a care request.
const topics: [string, RegExp, RegExp][] = [
  [
    'care-8',
    /\b(gau|tho|thu bong|nhoi bong|cuu bong)\b/,
    /\b(giat|ngam|ve sinh|lam sach|vet ban)\b/,
  ],
  [
    'care-7',
    /\btui\b/,
    /\b(lau|giat|lam sach|vet ban|ban chai|cha manh|ve sinh)\b/,
  ],
  [
    'care-2',
    /\b(len|ao|khan|vai det)\b/,
    /\b(may say|say kho|say nong|vao may .*kho)\b/,
  ],
  ['care-6', /\b(giat|len|tham nuoc)\b/, /\b(vat|xoan|bot nuoc|rao nuoc)\b/],
  [
    'care-1',
    /\b(len|ao|khan)\b/,
    /\b(phoi kho|phoi ao|phoi do|phoi len|phoi ngang|phoi the nao|hong kho|hong kieu|uot .*treo|treo .*uot)\b/,
  ],
  [
    'care-3',
    /\b(len|ao)\b/,
    /\b(gap hay treo|gap do|gap ao|gap hoac treo|cat do|cat ao|cat giu|xep do|trong tu|treo lau|bao quan)\b/,
  ],
  [
    'care-4',
    /\b(len|ao|vai)\b/,
    /\b(cuc xu|but xu|lay xu|cuc long|tay xu|xu long|bi xu)\b/,
  ],
  [
    'care-5',
    /\b(ao|len|soi|chi)\b/,
    /\b(vuong|rut soi|bung soi|bung .*chi|chi thua|chi nho ra|moc soi)\b/,
  ],
  ['care-9', /\b(non|mu|vong dau)\b/, /\b(thuoc|do dau|vong dau|so do)\b/],
  [
    'care-10',
    /\bao\b/,
    /\b(so do|do nguc|do vai|do chiec|tu do|do ao|can do|lay so do)\b/,
  ],
  [
    'care-11',
    /\b(dien thoai|smartphone)\b/,
    /\b(vua tui|lot tui|ca op|co op|do tui|long tui)\b/,
  ],
  [
    'care-15',
    /\b(dan|knitting)\b/,
    /\b(moc|crochet|dau cong)\b.*\b(khac|khac nhau|phan biet)\b|\b(phan biet|khac gi).*\b(moc|crochet|que dan)\b/,
  ],
  ['care-14', /\b(moc|dan)\b/, /\b(dem tu dau|quen .*moc|quen .*hang)\b/],
  [
    'care-12',
    /\b(moc|crochet)\b/,
    /\b(moi hoc|moi tap|moi bat dau|lan dau|bat dau (?!lai)|chua biet)\b/,
  ],
  [
    'care-13',
    /\b(kim|mui moc)\b/,
    /\b(co may|kich thuoc|co kim|chat qua|qua chat|thua|doi kim)\b/,
  ],
  [
    'care-14',
    /\b(kep|ghim|moc)\b/,
    /\b(dem tu dau|quen .*moc|mui dau|dau vong|het vong|chuyen .*ghim|danh dau .*vong)\b/,
  ],
  [
    'care-16',
    /\b(dan|moc)\b/,
    /\b(mau thu|mieng mau|o thu|thu mot o|so so hang|do cang)\b/,
  ],
  [
    'care-17',
    /\b(cuon|soi|ma mau)\b/,
    /\b(nhuom|lech|dong deu|tong mau|khac mau)\b/,
  ],
  [
    'care-18',
    /\b(cuon|len|soi)\b/,
    /\b(nhan tren|tem|nhan cuon|cung so gam|khoi luong|chieu dai)\b/,
  ],
  [
    'care-19',
    /\bmau\b/,
    /\b(anh chup|man hinh|hien thi|ngoai doi|mau that|thuc te)\b/,
  ],
  [
    'care-20',
    /\bmau\b/,
    /\b(size|co)\b.*\b(mo di|bi mo|khac nhau|khong chon|het hang)\b|\b(khong bam|khong chon|bi mo).*\b(size|co)\b/,
  ],
];
export function careIntent(
  message: string,
  faq: { id?: string; question: string; answer: string }[],
) {
  const text = normalized(message);
  if (
    /\b(phoi voi|phoi do voi|tim mua|muon mua|mua ca|du mua|moc khoa|them vao gio|mua kim|mua soi|con hang|gia ban|\d+ ?k\b|tang ban|dat mua|goi y|duoi \d|gia bao nhieu)\b/.test(
      text,
    )
  )
    return;
  if (/\b\d+\s*(?:cm|phan)\b/.test(text) && /\b(vanh|mu|non)\b/.test(text))
    return;
  const topic = topics.find(
    ([, subject, action]) => subject.test(text) && action.test(text),
  );
  if (!topic) return;
  const entry = careFaq.find((x) => x.id === topic[0]);
  return (
    entry &&
    faq.find(
      (row) =>
        row.id === entry.id ||
        normalized(row.question) === normalized(entry.question),
    )
  );
}
