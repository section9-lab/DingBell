export declare const SETTINGS_FILE: string;

export interface DesktopSettings {
  aiModelAllowedHosts: string[];
  warning?: string | undefined;
}

export declare function normalizeAllowedHost(value: unknown): string | undefined;
export declare function normalizeAllowedHosts(value: unknown): string[];
export declare function readDesktopSettings(path: string): DesktopSettings;
export declare function settingsEnvironment(
  settings: DesktopSettings | undefined,
  inherited?: Record<string, string | undefined>,
): { AI_MODEL_ALLOWED_HOSTS?: string };
