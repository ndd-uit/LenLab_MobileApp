import type { INestApplication } from '@nestjs/common';
import { json } from 'express';
import type { Request, Response, NextFunction } from 'express';

export function configureMediaBodyParser(app: INestApplication) {
  const parseExcel = json({ limit: '32mb' });
  app.use(
    '/api/admin/manage/excel',
    function parseWorkbook(req: Request, res: Response, next: NextFunction) {
      parseExcel(req, res, next);
    },
  );
  const parseMedia = json({ limit: '70mb' });
  // Nest detects parsers by function name. Mounting jsonParser directly on
  // one path prevents Nest from installing its default parser on other paths.
  app.use(
    '/api/media',
    function parseMediaUpload(req: Request, res: Response, next: NextFunction) {
      parseMedia(req, res, next);
    },
  );
}
