import { AppError } from '@/lib/api/errors';

export interface UploadProgress {
  loaded: number;
  total: number;
  percent: number;
}

export interface UploadFileOptions {
  uploadUrl: string;
  file: File;
  onProgress?: (progress: UploadProgress) => void;
  signal?: AbortSignal;
}

/**
 * Uploads a File directly to a signed storage URL via XMLHttpRequest
 * so real byte-level upload progress can be reported and cancelled.
 */
export function uploadFileToSignedUrl({
  uploadUrl,
  file,
  onProgress,
  signal,
}: UploadFileOptions): Promise<void> {
  return new Promise((resolve, reject) => {
    if (signal?.aborted) {
      reject(
        new AppError({
          code: 'ABORTED',
          message: 'Upload cancelled.',
          retryable: false,
        }),
      );
      return;
    }

    const xhr = new XMLHttpRequest();

    const cleanup = () => {
      if (signal) {
        signal.removeEventListener('abort', onAbort);
      }
    };

    const onAbort = () => {
      xhr.abort();
    };

    if (signal) {
      signal.addEventListener('abort', onAbort, { once: true });
    }

    xhr.upload.addEventListener('progress', (event) => {
      if (!onProgress) return;
      const total = event.lengthComputable && event.total > 0 ? event.total : file.size;
      const percent = total > 0 ? Math.min(100, Math.round((event.loaded / total) * 100)) : 0;
      onProgress({ loaded: event.loaded, total, percent });
    });

    xhr.addEventListener('load', () => {
      cleanup();
      if (xhr.status >= 200 && xhr.status < 300) {
        onProgress?.({ loaded: file.size, total: file.size, percent: 100 });
        resolve();
        return;
      }

      if (xhr.status === 413) {
        reject(
          new AppError({
            code: 'FILE_TOO_LARGE',
            message: 'This file exceeds the storage upload size limit.',
            retryable: false,
            status: 413,
          }),
        );
        return;
      }

      reject(
        new AppError({
          code: 'SERVER_ERROR',
          message: 'File upload failed. Please try again.',
          retryable: xhr.status >= 500 || xhr.status === 429,
          status: xhr.status,
        }),
      );
    });

    xhr.addEventListener('error', () => {
      cleanup();
      reject(
        new AppError({
          code: 'NETWORK_ERROR',
          message: 'Upload interrupted due to a network error. Please try again.',
          retryable: true,
        }),
      );
    });

    xhr.addEventListener('abort', () => {
      cleanup();
      reject(
        new AppError({
          code: 'ABORTED',
          message: 'Upload cancelled.',
          retryable: false,
        }),
      );
    });

    xhr.open('PUT', uploadUrl);
    if (file.type) {
      xhr.setRequestHeader('Content-Type', file.type);
    }
    xhr.send(file);
  });
}
