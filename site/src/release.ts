import versionFile from '../../macos/VERSION?raw';

export const repository = 'https://github.com/richard-better/menagerie';
export const version = versionFile.trim();
// The release workflow publishes the version in macos/VERSION, so the site
// built from the same commit names the file it published.
export const download = `${repository}/releases/latest/download/Menagerie-${version}.zip`;
