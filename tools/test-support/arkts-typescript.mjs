import { createRequire } from 'node:module';
import { existsSync } from 'node:fs';

const require = createRequire(import.meta.url);

/**
 * Load the TypeScript compiler bundled with DevEco Studio, or a locally
 * installed TypeScript package when running the pure JavaScript test harness.
 */
export function loadArkTsTypeScript() {
  const candidates = [
    process.env.ARKTS_TYPESCRIPT,
    process.env.DEVECO_STUDIO_TYPESCRIPT,
    '/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript',
    '/Applications/DevEco Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'
  ].filter((value) => typeof value === 'string' && value.length > 0);

  for (const candidate of candidates) {
    if (!existsSync(candidate)) continue;
    try {
      return require(candidate);
    } catch (_) {
      // Try the next SDK installation.
    }
  }

  try {
    return require('typescript');
  } catch (_) {
    throw new Error(
      'ArkTS TypeScript was not found. Set ARKTS_TYPESCRIPT to the DevEco Studio TypeScript directory.'
    );
  }
}
