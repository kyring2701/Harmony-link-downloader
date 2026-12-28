export const init: (dataDir: string, downloadDir: string, appVersion: string) => string;
export const invoke: (requestJson: string) => string;
export const pollEvents: () => string;
export const shutdown: () => string;
