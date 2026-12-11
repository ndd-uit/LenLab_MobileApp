import { Logger, ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module.js';
import { AllExceptionsFilter } from './common/filters/http-exception.filter.js';
import { configureMediaBodyParser } from './common/media-body-parser.js';

async function bootstrap() {
  const logger = new Logger('Bootstrap');
  const app = await NestFactory.create(AppModule);
  // Render terminates HTTP at its reverse proxy; never read arbitrary X-Forwarded-For directly.
  if (process.env.RENDER === 'true')
    app.getHttpAdapter().getInstance().set('trust proxy', 1);
  configureMediaBodyParser(app);

  // 1. Cấu hình CORS cho Flutter App & Web Admin
  app.enableCors({
    origin: '*',
    methods: 'GET,HEAD,PUT,PATCH,POST,DELETE,OPTIONS',
  });

  // 2. Global Exception Filter
  app.useGlobalFilters(new AllExceptionsFilter());

  // 3. Global prefix: /api
  app.setGlobalPrefix('api');

  // 4. Validation Pipe tự động kiểm tra DTO
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      forbidNonWhitelisted: true,
    }),
  );

  // 5. Cấu hình Swagger API Documentation
  const config = new DocumentBuilder()
    .setTitle('LENLAB Mobile API')
    .setDescription(
      'Hệ thống REST API cho ứng dụng LENLAB - Sản phẩm len handmade, Chatbot AI Gemini, VNPay',
    )
    .setVersion('1.0')
    .addBearerAuth()
    .build();

  const document = SwaggerModule.createDocument(app, config);
  SwaggerModule.setup('api/docs', app, document);

  const port = process.env.PORT ?? 3000;
  await app.listen(port);
  logger.log(`🚀 LENLAB Backend is running at: http://localhost:${port}/api`);
  logger.log(
    `📚 Swagger API Docs available at: http://localhost:${port}/api/docs`,
  );
}

await bootstrap();
