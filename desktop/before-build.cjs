// The desktop runtime ships the self-contained Node build in `dist/node` and
// reads no production `node_modules`. Returning false tells electron-builder to
// skip dependency install/rebuild and node_modules collection entirely.
module.exports = () => false;
