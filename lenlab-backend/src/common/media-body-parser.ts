import type { INestApplication } from '@nestjs/common';
import { json } from 'express';
import type { Request, Response, NextFunction } from 'express';

export function configureMediaBodyParser(app: INestApplication) {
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
