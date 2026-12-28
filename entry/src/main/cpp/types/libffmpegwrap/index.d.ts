export interface MediaProcessRequest {
  inputs: string[];
  output: string;
  audioOnly: boolean;
  audioCodec: string;
  audioBitrate: number;
  start: number;
  duration: number;
  title: string;
}
export interface MediaProcessResult {
  ok: boolean;
  error: string;
  output: string;
  doneMs: number;
  totalMs: number;
}
export interface MediaProgressInfo {
  doneMs: number;
  totalMs: number;
  running: boolean;
}
export const probe: (path: string) => string;
export const process: (req: MediaProcessRequest) => Promise<MediaProcessResult>;
export const progress: () => MediaProgressInfo;
export const cancel: () => boolean;
export const version: () => string;
