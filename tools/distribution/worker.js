/**
 * KaanUtil distribution Worker (Cloudflare Workers, ES module).
 *
 * Serves KaanUtil from a PRIVATE GitHub repository to "irm <worker> | iex". The repository stays
 * private and the GitHub token lives only in the Worker's secret GITHUB_TOKEN: it is sent to
 * api.github.com and nowhere else, and no response carries it or any upstream body or header.
 *
 *   GET /                        run.ps1 from the release branch, prefixed with this Worker's
 *   GET /run.ps1                 address: it downloads the package, checks its SHA-256 and
 *                                elevates itself, which the compiled script cannot do when piped
 *   GET /KaanUtil.ps1            the latest release's compiled script, byte for byte and streamed;
 *                                X-KaanUtil-SHA256 carries the release's expected SHA-256
 *   GET /KaanUtil_Release.zip        the latest release's slim portable ZIP archive, byte for byte and streamed
 *   GET /KaanUtil_Offline_Assets.zip the latest release's optional offline assets ZIP archive, byte for byte and streamed
 *   GET /release-checksums.txt       the latest release's SHA-256 list
 *   GET /tag/<tag>/...           the same four for one release
 *   GET /health                  "ok", without calling GitHub
 *
 * With the ACCESS_KEY secret set, every path must start with /k/<ACCESS_KEY>; anything else is 404.
 * Responses are cached at the edge for CACHE_SECONDS so GitHub's rate limit is never the bottleneck.
 */

const GITHUB_API = 'https://api.github.com';
const USER_AGENT = 'kaanutil-distribution-worker';
const SCRIPT_ASSET = 'KaanUtil.ps1';
const CHECKSUM_ASSET = 'release-checksums.txt';
const ZIP_ASSET = 'KaanUtil_Release.zip';
const OFFLINE_ZIP_ASSET = 'KaanUtil_Offline_Assets.zip';
const CACHE_SECONDS = 300;
const NAME_PATTERN = /^[A-Za-z0-9._-]{1,100}$/;
const TAG_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,100}$/;
const ORIGIN_PATTERN = /^(?:https:\/\/[A-Za-z0-9.-]+(?::\d{1,5})?|http:\/\/(?:localhost|127\.0\.0\.1)(?::\d{1,5})?)$/;
// The asset API answers with a redirect to a pre-signed download address on these hosts
const ASSET_HOST_PATTERN = /^(?:[a-z0-9-]+\.)*(?:githubusercontent\.com|github\.com)$/i;
const CHECKSUM_LINE = /^\s*([0-9A-Fa-f]{64})\s+\*?KaanUtil\.ps1\s*$/m;

class UpstreamError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export default {
  async fetch(request, env, ctx) {
    try {
      return await handle(request, env, ctx);
    } catch (error) {
      // The reason goes to the Worker log only; the client gets a fixed message
      if (error instanceof UpstreamError) {
        console.log(`kaanutil: upstream ${error.status}: ${error.message}`);
        if (error.status === 404) {
          return textResponse(404, 'Yayinlanmis bir KaanUtil surumu bulunamadi.\n');
        }
        return textResponse(502, 'KaanUtil su anda alinamiyor; biraz sonra yeniden deneyin.\n');
      }
      // Own messages name the missing setting; none of them contains the token
      console.log(`kaanutil: ${error && error.message}`);
      return textResponse(500, 'Dagitim sunucusunda bir hata olustu.\n');
    }
  },
};

async function handle(request, env, ctx) {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return textResponse(405, 'Yalniz GET ve HEAD desteklenir.\n', { Allow: 'GET, HEAD' });
  }

  const url = new URL(request.url);
  let path = url.pathname;
  let keyPrefix = '';
  if (env.ACCESS_KEY) {
    if (!/^[A-Za-z0-9._~-]+$/.test(env.ACCESS_KEY)) {
      throw new Error('ACCESS_KEY contains forbidden characters');
    }
    const match = /^\/k\/([^/]+)(\/.*)?$/.exec(path);
    if (!match || !(await sameSecret(match[1], env.ACCESS_KEY))) {
      return notFound();
    }
    if (!/^[A-Za-z0-9._~-]+$/.test(match[1])) {
      return notFound();
    }
    keyPrefix = `/k/${match[1]}`;
    path = match[2] || '/';
  }

  if (path === '/health') {
    return textResponse(200, 'ok\n');
  }

  let tag = null;
  const tagMatch = /^\/tag\/([^/]+)(\/.*)$/.exec(path);
  if (tagMatch) {
    try {
      tag = decodeURIComponent(tagMatch[1]);
    } catch {
      return notFound();
    }
    if (!TAG_PATTERN.test(tag) || tag.includes('..')) {
      return notFound();
    }
    path = tagMatch[2];
  } else if (env.RELEASE_TAG) {
    if (!TAG_PATTERN.test(env.RELEASE_TAG) || env.RELEASE_TAG.includes('..')) {
      throw new Error('RELEASE_TAG is not a valid release tag');
    }
    tag = env.RELEASE_TAG;
  }

  let kind;
  if (path === '/' || path === '/run.ps1') {
    kind = 'bootstrap';
  } else if (path === `/${SCRIPT_ASSET}`) {
    kind = 'script';
  } else if (path === `/${CHECKSUM_ASSET}`) {
    kind = 'checksums';
  } else if (path === `/${ZIP_ASSET}`) {
    kind = 'zip';
  } else if (path === `/${OFFLINE_ZIP_ASSET}`) {
    kind = 'offline_zip';
  } else {
    return notFound();
  }

  const config = readConfig(env);
  const base = publicBase(env, url) + keyPrefix;
  const cacheKey = new Request(`${url.origin}/__kaanutil-cache/${encodeURIComponent(tag || 'latest')}/${kind}?base=${encodeURIComponent(base)}`);
  const isPrivate = Boolean(env.ACCESS_KEY);
  const cache = caches.default;
  const cached = isPrivate ? undefined : await cache.match(cacheKey);
  if (cached) {
    return request.method === 'HEAD' ? withoutBody(cached) : cached;
  }

  const response = kind === 'bootstrap'
    ? await bootstrapResponse(config, tag, base, isPrivate)
    : await assetResponse(config, tag, kind, isPrivate);
  if (!isPrivate) {
    ctx.waitUntil(cache.put(cacheKey, response.clone()));
  }
  return request.method === 'HEAD' ? withoutBody(response) : response;
}

function readConfig(env) {
  const owner = env.GITHUB_OWNER || '';
  const repo = env.GITHUB_REPO || '';
  const branch = env.GITHUB_BRANCH || 'master';
  if (!env.GITHUB_TOKEN) {
    throw new Error('GITHUB_TOKEN secret is not set');
  }
  if (!NAME_PATTERN.test(owner) || !NAME_PATTERN.test(repo) || !TAG_PATTERN.test(branch)) {
    throw new Error('GITHUB_OWNER, GITHUB_REPO or GITHUB_BRANCH is missing or invalid');
  }
  return { token: env.GITHUB_TOKEN, owner, repo, branch };
}

function publicBase(env, url) {
  // A custom domain can be pinned; otherwise the address the request came in on is used
  const candidate = (env.PUBLIC_BASE_URL || url.origin).replace(/\/+$/, '');
  if (!ORIGIN_PATTERN.test(candidate)) {
    throw new Error('PUBLIC_BASE_URL is not an https origin');
  }
  return candidate;
}

async function bootstrapResponse(config, tag, base, isPrivate = false) {
  const ref = tag || config.branch;
  const source = await github(config, `/repos/${config.owner}/${config.repo}/contents/run.ps1?ref=${encodeURIComponent(ref)}`, 'application/vnd.github.raw+json');
  let text = await source.text();
  // Invoke-Expression cannot run text that starts with a byte order mark
  if (text.charCodeAt(0) === 0xfeff) {
    text = text.slice(1);
  }
  // run.ps1 opens with param(), which must be the first statement of whatever runs it, so it is
  // wrapped in a single-quoted here-string (taken literally) and run as a script block. A line
  // starting with '@ would end the here-string early.
  if (/(?:^|[\r\n])[ \t]*'@/.test(text)) {
    throw new UpstreamError(502, "run.ps1 has a line starting with '@ and cannot be wrapped");
  }
  // Values are validated (ORIGIN_PATTERN / TAG_PATTERN / ACCESS_KEY guard); escape quotes defensively
  const safeBase = String(base).replace(/'/g, "''");
  const safeTag = String(tag || 'latest').replace(/'/g, "''");
  const body = [
    `$env:KAANUTIL_DIST_BASE = '${safeBase}'`,
    `$env:KAANUTIL_REF = '${safeTag}'`,
    "& ([scriptblock]::Create(@'",
    text.replace(/\s+$/, ''),
    "'@))",
    '',
  ].join('\r\n');
  return textResponse(200, body, cacheHeaders(isPrivate));
}

async function assetResponse(config, tag, kind, isPrivate = false) {
  const releasePath = tag
    ? `/repos/${config.owner}/${config.repo}/releases/tags/${encodeURIComponent(tag)}`
    : `/repos/${config.owner}/${config.repo}/releases/latest`;
  const release = await (await github(config, releasePath, 'application/vnd.github+json')).json();
  const assets = Array.isArray(release.assets) ? release.assets : [];
  const version = String(release.tag_name || '');
  const versionHeader = TAG_PATTERN.test(version) ? { 'X-KaanUtil-Version': version } : {};

  if (kind === 'zip' || kind === 'offline_zip') {
    const targetZipName = kind === 'offline_zip' ? OFFLINE_ZIP_ASSET : ZIP_ASSET;
    const zipAsset = assets.find((asset) => asset.name === targetZipName);
    if (!zipAsset) {
      throw new UpstreamError(404, `release ${release.tag_name} has no ${targetZipName}`);
    }
    const zipBody = await downloadAsset(config, zipAsset);
    return new Response(zipBody, {
      status: 200,
      headers: {
        'Content-Type': 'application/zip',
        'Content-Disposition': `attachment; filename="${targetZipName}"`,
        'X-Content-Type-Options': 'nosniff',
        ...versionHeader,
        ...cacheHeaders(isPrivate),
      },
    });
  }

  const scriptAsset = assets.find((asset) => asset.name === SCRIPT_ASSET);
  const checksumAsset = assets.find((asset) => asset.name === CHECKSUM_ASSET);
  if (!scriptAsset || !checksumAsset) {
    throw new UpstreamError(404, `release ${release.tag_name} has no ${SCRIPT_ASSET} or ${CHECKSUM_ASSET}`);
  }

  const checksumText = await new Response(await downloadAsset(config, checksumAsset)).text();
  if (kind === 'checksums') {
    return textResponse(200, checksumText, { ...cacheHeaders(isPrivate), ...versionHeader });
  }

  const expected = CHECKSUM_LINE.exec(checksumText);
  if (!expected) {
    throw new UpstreamError(502, `${CHECKSUM_ASSET} of ${version} lists no SHA-256 for ${SCRIPT_ASSET}`);
  }
  // Streamed, not buffered and hashed here: hashing ~3 MB per request would not fit the Workers
  // Free plan's CPU limit, and a check here would add nothing, since whoever can replace one
  // asset of the release can replace the list as well. run.ps1 checks the download against the
  // list and refuses a mismatch (fail-closed); the expected value is also passed in a header.
  const body = await downloadAsset(config, scriptAsset);
  return new Response(body, {
    status: 200,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'X-Content-Type-Options': 'nosniff',
      'X-KaanUtil-SHA256': expected[1].toUpperCase(),
      ...versionHeader,
      ...cacheHeaders(isPrivate),
    },
  });
}

async function github(config, path, accept) {
  const response = await fetch(GITHUB_API + path, {
    headers: {
      Authorization: `Bearer ${config.token}`,
      Accept: accept,
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': USER_AGENT,
    },
  });
  if (!response.ok) {
    // A private repository the token cannot read answers 404 as well
    throw new UpstreamError(response.status === 404 ? 404 : response.status, `GitHub ${response.status} for ${path.split('?')[0]}`);
  }
  return response;
}

async function downloadAsset(config, asset) {
  const assetUrl = String(asset.url || '');
  if (!assetUrl.startsWith(`${GITHUB_API}/`)) {
    throw new UpstreamError(502, `asset ${asset.name} is not served by the GitHub API`);
  }
  const first = await fetch(assetUrl, {
    headers: {
      Authorization: `Bearer ${config.token}`,
      Accept: 'application/octet-stream',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': USER_AGENT,
    },
    // Followed by hand: the pre-signed address must not receive the token
    redirect: 'manual',
  });
  if (first.status >= 300 && first.status < 400) {
    const location = first.headers.get('Location');
    let target = null;
    try {
      target = location ? new URL(location, assetUrl) : null;
    } catch {
      target = null;
    }
    if (!target || target.protocol !== 'https:' || !ASSET_HOST_PATTERN.test(target.hostname)) {
      throw new UpstreamError(502, `asset ${asset.name} redirected to an unexpected address`);
    }
    const second = await fetch(target.toString(), { headers: { 'User-Agent': USER_AGENT } });
    if (!second.ok) {
      throw new UpstreamError(second.status === 404 ? 404 : 502, `download of ${asset.name} returned ${second.status}`);
    }
    return second.body;
  }
  if (!first.ok) {
    throw new UpstreamError(first.status === 404 ? 404 : 502, `asset ${asset.name} returned ${first.status}`);
  }
  return first.body;
}

async function sameSecret(given, expected) {
  // Compares digests so the time taken does not depend on where the strings differ
  const encoder = new TextEncoder();
  const [a, b] = await Promise.all([
    crypto.subtle.digest('SHA-256', encoder.encode(String(given))),
    crypto.subtle.digest('SHA-256', encoder.encode(String(expected))),
  ]);
  const left = new Uint8Array(a);
  const right = new Uint8Array(b);
  let difference = 0;
  for (let index = 0; index < left.length; index++) {
    difference |= left[index] ^ right[index];
  }
  return difference === 0;
}

function cacheHeaders(isPrivate = false) {
  if (isPrivate) {
    return { 'Cache-Control': `private, max-age=${CACHE_SECONDS}` };
  }
  return { 'Cache-Control': `public, max-age=${CACHE_SECONDS}` };
}

function textResponse(status, body, extraHeaders = {}) {
  return new Response(body, {
    status,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'X-Content-Type-Options': 'nosniff',
      'Cache-Control': 'no-store',
      ...extraHeaders,
    },
  });
}

function notFound() {
  return textResponse(404, 'Bulunamadi.\n');
}

function withoutBody(response) {
  return new Response(null, { status: response.status, headers: response.headers });
}
