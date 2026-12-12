// ArkUI editor exports (editor_surface.cpp).
export const ready: () => number;
export const execute: (command: string, params: string, keepFrame: boolean) => string;
export const openPhoto: (fd: number) => number;
export const view: () => string;
export const history: () => string;
export const present: () => number;
export const rebuild: () => number;
export const beginPreview: () => number;
export const pollPreview: () => number;

// Swift runtime plumbing (harmony_app_host.cpp): the main queue that renders
// on after the first frame only pumps once the ability context is attached.
export const attachNativeAPI: (context: object) => boolean;
export const detachNativeAPI: (context: object) => boolean;
export const registerUiRequest: (handler: (what: string) => boolean) => boolean;
export const registerPublishImage: (handler: (path: string) => boolean) => boolean;
export const pickedDocumentFd: (fd: number) => number;
export const pickedImageFd: (fd: number) => number;
export const pickedBatch: (payload: string) => number;
export const pickedPhotoLayer: (path: string) => number;

// CrossSwift host exports (harmony_app_host.cpp). The SwiftUI tree arrives as
// JSON through the mount callback; input goes back as numbered events.
export const setAppDataDir: (path: string) => void;
export const mountApp: (
  onTree: (json: string) => void,
  width: number,
  height: number,
  pixelsPerPoint: number,
) => void;
export const mountSurface: (
  surfaceId: number,
  onTree: (json: string) => void,
  width: number,
  height: number,
  pixelsPerPoint: number,
) => void;
export const resizeApp: (width: number, height: number) => void;
export const resizeSurface: (surfaceId: number, width: number, height: number) => void;
export const setColorScheme: (isDark: boolean) => void;
export const appEvent: (id: number, event: number, text: string) => void;
export const surfaceEvent: (surfaceId: number, id: number, event: number, text: string) => void;
export const unmountApp: () => void;
export const unmountSurface: (surfaceId: number) => void;
