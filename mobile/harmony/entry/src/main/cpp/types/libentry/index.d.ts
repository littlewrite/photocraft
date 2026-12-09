export const ready: () => number;
export const execute: (command: string, params: string, keepFrame: boolean) => string;
export const openPhoto: (fd: number) => number;
export const view: () => string;
export const present: () => number;
export const rebuild: () => number;
export const beginPreview: () => number;
export const pollPreview: () => number;
