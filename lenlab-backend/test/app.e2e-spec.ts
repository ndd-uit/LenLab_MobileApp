import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types.js';
import { AppModule } from './../src/app.module.js';
import { AuthService } from '../src/auth/auth.service.js';
import { configureMediaBodyParser } from '../src/common/media-body-parser.js';
import { ContentService } from '../src/features/content.service.js';

describe('AppController (e2e)', () => {
  let app: INestApplication<App>;

  beforeEach(async () => {
    vi.stubEnv('JWT_SECRET', 'isolated-e2e-test-signing-key-only');
    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleFixture.createNestApplication();
    configureMediaBodyParser(app);
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        forbidNonWhitelisted: true,
        transform: true,
      }),
    );
    await app.init();
  });

  it('/ (GET)', () => {
    return request(app.getHttpServer())
      .get('/')
      .expect(200)
      .expect('Hello World!');
  });
  it('parses login JSON when the scoped media parser is mounted', async () => {
    const login = vi
      .spyOn(app.get(AuthService), 'login')
      .mockResolvedValue({ accessToken: 'test' } as never);
    const credentials = { email: 'admin@lenlab.local', password: 'admin' };
    await request(app.getHttpServer())
      .post('/auth/login')
      .send(credentials)
      .expect(200);
    expect(login).toHaveBeenCalledWith(expect.objectContaining(credentials));
  });
  it.each([
    '/addresses',
    '/support',
    '/admin/manage/metadata',
    '/admin/manage/products',
    '/admin/erp/orders',
    '/admin/erp/customers',
    '/admin/erp/revenue',
    '/admin/erp/inventory',
    '/admin/erp/cases',
    '/admin/erp/media',
  ])('requires authentication for %s', async (path) => {
    await request(app.getHttpServer()).get(path).expect(401);
  });
  it('serves the public banner feed without an admin token', async () => {
    const banner = { id: 'banner-test', title: 'Test banner', image: 'https://example.test/banner.png', link: null };
    const spy = vi.spyOn(app.get(ContentService), 'banners').mockResolvedValue([banner]);
    await request(app.getHttpServer()).get('/content/banners').expect(200, [banner]);
    expect(spy).toHaveBeenCalledOnce();
  });
  it.each(['/blogs', '/library', '/returns'])(
    'keeps the excluded %s API out of the app',
    async (path) => {
      await request(app.getHttpServer()).get(path).expect(404);
    },
  );
  it('requires authentication to cancel an order', async () => {
    await request(app.getHttpServer())
      .post('/orders/00000000-0000-4000-8000-000000000001/cancel')
      .expect(401);
  });

  afterEach(async () => {
    vi.unstubAllEnvs();
    await app.close();
  });
});
