export declare const UPDATE_REPOSITORY: string;
export declare const RELEASES_URL: string;

export type VersionTuple = [number, number, number];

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
  stagingApp: string;
}

export declare function versionFromTag(tag: unknown): VersionTuple | undefined;
export declare function isNewerVersion(candidate: unknown, current: unknown): boolean;
export declare function parseSha256Sums(text: string): Map<string, string>;
export declare function selectReleaseAssets(release: GitHubRelease): { zip: ReleaseAsset; sums: ReleaseAsset };
export declare function fetchLatestRelease(fetchImpl?: typeof fetch): Promise<GitHubRelease>;
export declare function verifyDownload(path: string, sumsText: string, assetName: string): Promise<string>;
export declare function prepareUpdate(release: GitHubRelease, directory: string, fetchImpl?: typeof fetch): Promise<PreparedUpdate>;
export declare function installPreparedUpdate(options: {
  stagingApp: string;
  destination: string;
  backupDirectory: string;
  pid: number;
}): Promise<string>;
