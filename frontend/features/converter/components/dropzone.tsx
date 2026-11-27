'use client';

import { useEffect, useRef, useState, type DragEvent, type KeyboardEvent } from 'react';
import { AlertTriangle, ArrowDown, ArrowUp, FileText, FileUp, GripVertical, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { FormatChip } from '@/features/converter/components/format-chip';
import type { DetectedFile } from '@/lib/formats/detect';
import { truncateMiddle } from '@/lib/formats/targets';
import { cn } from '@/lib/utils';

export interface DropzoneProps {
  files: File[];
  detectedFiles?: DetectedFile[];
  expectedSourceFormat?: string;
  allowMultiFile?: boolean;
  disabled?: boolean;
  onFilesSelected: (files: File[]) => void;
  onResolveMismatch?: (index: number, detectedFormat: string) => void;
  onReorderFiles: (fromIndex: number, toIndex: number) => void;
  onRemoveFile: (index: number) => void;
}

export function Dropzone({
  files,
  detectedFiles = [],
  expectedSourceFormat,
  allowMultiFile = false,
  disabled = false,
  onFilesSelected,
  onResolveMismatch,
  onReorderFiles,
  onRemoveFile,
}: DropzoneProps) {
  const inputRef = useRef<HTMLInputElement>(null);
  const [dragState, setDragState] = useState<'idle' | 'valid' | 'invalid'>('idle');
  const [draggedIndex, setDraggedIndex] = useState<number | null>(null);

  useEffect(() => {
    if (disabled) return;
    const handlePaste = (event: ClipboardEvent) => {
      const pastedFiles = Array.from(event.clipboardData?.files ?? []);
      if (pastedFiles.length === 0) return;
      event.preventDefault();
      if (allowMultiFile && files.length > 0) {
        onFilesSelected([...files, ...pastedFiles]);
      } else {
        onFilesSelected(allowMultiFile ? pastedFiles : [pastedFiles[0]!]);
      }
    };

    window.addEventListener('paste', handlePaste);
    return () => window.removeEventListener('paste', handlePaste);
  }, [disabled, allowMultiFile, files, onFilesSelected]);

  const handleDragOver = (event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    if (disabled) return;
    if (expectedSourceFormat && event.dataTransfer.items.length > 0) {
      const firstItem = event.dataTransfer.items[0];
      if (firstItem && firstItem.kind === 'file' && firstItem.type) {
        const expectedMimePart = expectedSourceFormat.toLowerCase();
        const looksMismatched =
          (expectedMimePart === 'pdf' && !firstItem.type.includes('pdf')) ||
          (expectedMimePart === 'png' && !firstItem.type.includes('png')) ||
          ((expectedMimePart === 'jpg' || expectedMimePart === 'jpeg') &&
            !firstItem.type.includes('jpeg'));
        if (looksMismatched) {
          setDragState('invalid');
          return;
        }
      }
    }
    setDragState('valid');
  };

  const handleDrop = (event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    setDragState('idle');
    if (disabled) return;

    const dropped = Array.from(event.dataTransfer.files);
    if (dropped.length === 0) return;
    if (allowMultiFile && files.length > 0) {
      onFilesSelected([...files, ...dropped]);
    } else {
      onFilesSelected(allowMultiFile ? dropped : [dropped[0]!]);
    }
  };

  const handleZoneKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (disabled) return;
    if (event.target !== event.currentTarget) return;
    if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault();
      inputRef.current?.click();
    }
  };

  return (
    <div className="space-y-4">
      <div
        role="region"
        tabIndex={disabled ? -1 : 0}
        aria-label="File upload dropzone. Press Enter or Space to choose a file."
        onKeyDown={handleZoneKeyDown}
        onDragOver={handleDragOver}
        onDragLeave={() => setDragState('idle')}
        onDrop={handleDrop}
        className={cn(
          'flex flex-col items-center justify-center gap-3 rounded-card border border-dashed px-4 py-10 text-center transition-colors duration-150 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary-text',
          dragState === 'valid'
            ? 'border-primary bg-primary-tint'
            : dragState === 'invalid'
              ? 'border-status-error bg-status-error-tint'
              : 'border-border bg-bg',
          disabled && 'pointer-events-none opacity-60',
        )}
      >
        <div className="flex h-12 w-12 items-center justify-center rounded-card bg-primary-tint text-primary-text">
          <FileUp className="h-6 w-6" strokeWidth={1.75} aria-hidden="true" />
        </div>

        <div className="space-y-1">
          <p className="font-heading text-base font-semibold text-text">
            {dragState === 'invalid' && expectedSourceFormat
              ? `Expected a ${expectedSourceFormat.toUpperCase()} file`
              : expectedSourceFormat && files.length === 0
                ? allowMultiFile
                  ? `Drop ${expectedSourceFormat.toUpperCase()} files here`
                  : `Drop a ${expectedSourceFormat.toUpperCase()} file here`
                : allowMultiFile
                  ? 'Drop files here to convert or merge'
                  : 'Drop a file here to convert'}
          </p>
          <p className="text-sm text-text-muted">
            Or choose from your device, or paste a file from your clipboard.
          </p>
          <p className="text-xs text-text-muted">
            Up to 50 MB (15 MB for Office files) · Deleted automatically after 24 hours
          </p>
        </div>

        <input
          ref={inputRef}
          type="file"
          multiple={allowMultiFile}
          disabled={disabled}
          aria-label="Choose file to convert"
          className="sr-only"
          onChange={(e) => {
            const chosen = Array.from(e.target.files ?? []);
            if (chosen.length > 0) {
              if (allowMultiFile && files.length > 0) {
                onFilesSelected([...files, ...chosen]);
              } else {
                onFilesSelected(allowMultiFile ? chosen : [chosen[0]!]);
              }
            }
            e.target.value = '';
          }}
        />

        <Button
          type="button"
          variant="secondary"
          disabled={disabled}
          onClick={() => inputRef.current?.click()}
        >
          {files.length > 0 ? (allowMultiFile ? 'Add more files' : 'Choose another file') : 'Choose file'}
        </Button>
      </div>

      {files.length > 0 && (
        <ul aria-label="Selected files" className="space-y-2">
          {files.map((file, index) => {
            const detected = detectedFiles[index];
            const effectiveFmt = detected?.effectiveFormat ?? '';
            const mismatch = detected?.mismatch;

            return (
              <li
                key={`${file.name}-${file.size}-${index}`}
                draggable={allowMultiFile && files.length > 1 && !disabled}
                onDragStart={() => setDraggedIndex(index)}
                onDragOver={(e) => {
                  if (allowMultiFile && draggedIndex !== null && draggedIndex !== index) {
                    e.preventDefault();
                  }
                }}
                onDrop={(e) => {
                  e.preventDefault();
                  if (draggedIndex !== null && draggedIndex !== index) {
                    onReorderFiles(draggedIndex, index);
                  }
                  setDraggedIndex(null);
                }}
                onDragEnd={() => setDraggedIndex(null)}
                className="space-y-2 rounded-control border border-border bg-bg px-3 py-2.5"
              >
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div className="flex min-w-0 flex-1 items-center gap-3">
                    {allowMultiFile && files.length > 1 && (
                      <GripVertical
                        className="h-4 w-4 shrink-0 text-text-muted"
                        strokeWidth={1.75}
                        aria-hidden="true"
                      />
                    )}
                    <FileText
                      className="h-4 w-4 shrink-0 text-primary-text"
                      strokeWidth={1.75}
                      aria-hidden="true"
                    />
                    <div className="min-w-0 flex-1 space-y-1">
                      <p className="font-mono text-sm font-medium text-text" title={file.name}>
                        {truncateMiddle(file.name)}
                      </p>
                      <FormatChip format={effectiveFmt} sizeBytes={file.size} />
                    </div>
                  </div>

                  <div className="flex items-center gap-1">
                    {allowMultiFile && files.length > 1 && (
                      <>
                        <Button
                          type="button"
                          variant="ghost"
                          size="icon"
                          disabled={disabled || index === 0}
                          aria-label={`Move ${file.name} up`}
                          onClick={() => onReorderFiles(index, index - 1)}
                        >
                          <ArrowUp className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
                        </Button>
                        <Button
                          type="button"
                          variant="ghost"
                          size="icon"
                          disabled={disabled || index === files.length - 1}
                          aria-label={`Move ${file.name} down`}
                          onClick={() => onReorderFiles(index, index + 1)}
                        >
                          <ArrowDown className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
                        </Button>
                      </>
                    )}
                    <Button
                      type="button"
                      variant="ghost"
                      size="icon"
                      disabled={disabled}
                      aria-label={`Remove ${file.name}`}
                      onClick={() => onRemoveFile(index)}
                    >
                      <X className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
                    </Button>
                  </div>
                </div>

                {mismatch && (
                  <div
                    role="status"
                    className="flex flex-wrap items-center justify-between gap-2 rounded-control border border-border bg-status-warning-tint px-3 py-2 text-xs text-text"
                  >
                    <span className="flex items-center gap-2">
                      <AlertTriangle
                        className="h-3.5 w-3.5 shrink-0 text-status-warning"
                        strokeWidth={1.75}
                        aria-hidden="true"
                      />
                      {mismatch.message}
                    </span>
                    {onResolveMismatch && (
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        onClick={() => onResolveMismatch(index, mismatch.detectedFormat)}
                      >
                        Convert as {mismatch.detectedFormat.toUpperCase()}
                      </Button>
                    )}
                  </div>
                )}
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
