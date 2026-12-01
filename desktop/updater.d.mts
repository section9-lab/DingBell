export declare const UPDATE_REPOSITORY: string;
export declare const RELEASES_URL: string;

export type VersionTuple = [number, number, number];
export type UpdatePlatform = 'darwin' | 'win32' | 'linux';
export type UpdateArch = 'x64' | 'arm64' | 'ia32' | 'arm64' | string;

export interface ReleaseAsset {
  name: string;
  browser_download_url: string;
}

export interface GitHubRelease {
  tag_name: string;
  assets?: ReleaseAsset[];
}

export interface PreparedUpdate {
  version: string;
  kind: 'bundle' | 'installer';
  path: string;
}

export declare function versionFromTag(tag: unknown): VersionTuple | undefined;
export declare function isNewerVersion(candidate: unknown, current: unknown): boolean;
export declare function parseSha256Sums(text: string): Map<string, string>;
export declare function releaseArtifactName(version: unknown, platform: UpdatePlatform, arch: UpdateArch): string;
export declare function selectReleaseAssets(
  release: GitHubRelease,
  platform: UpdatePlatform,
  arch: UpdateArch,
): { artifact: ReleaseAsset; sums: ReleaseAsset };
export declare function fetchLatestRelease(fetchImpl?: typeof fetch): Promise<GitHubRelease>;
export declare function verifyDownload(path: string, sumsText: string, assetName: string): Promise<string>;
export declare function prepareUpdate(
  release: GitHubRelease,
  directory: string,
  options?: { platform?: UpdatePlatform; arch?: UpdateArch; fetchImpl?: typeof fetch },
): Promise<PreparedUpdate>;
export declare function installPreparedUpdate(options: {
  prepared: PreparedUpdate;
  destination?: string;
  appExecutable?: string;
  backupDirectory?: string;
  pid: number;
  platform?: UpdatePlatform;
}): Promise<string>;
