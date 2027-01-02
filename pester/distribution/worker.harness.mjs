// Exercises tools/distribution/worker.js against a fake GitHub, without the network.
// Prints one JSON object per case: { name, pass, detail }. Run: node worker.harness.mjs <worker.js>
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';

const workerPath = process.argv[2];
const source = await readFile(workerPath, 'utf8');
const worker = (await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'))).default;

const TOKEN = 'fake-test-token-value-not-a-real-secret-0123456789';
const ORIGIN = 'https://kaanutil.test.workers.dev';
const BOM = '﻿';
const SCRIPT = Buffer.from(BOM + '# compiled KaanUtil\r\nWrite-Host "Merhaba"\r\n', 'utf8');
const SCRIPT_HASH = createHash('sha256').update(SCRIPT).digest('hex').toUpperCase();
const ZIP = Buffer.from('PK\x03\x04fake-kaanutil-release-zip', 'binary');
const OFFLINE_ZIP = Buffer.from('PK\x03\x04fake-kaanutil-offline-assets-zip', 'binary');
const RUN_PS1 = BOM + '#Requires -Version 5.1\r\nparam([string]$Ref)\r\n"run.ps1 body"\r\n';

let calls = [];
let scenario = {};

function resetScenario(overrides = {}) {
  calls = [];
  scenario = {
    releaseStatus: 200,
    checksums: `# KaanUtil Release Integrity Hashes (SHA-256)\n\n${SCRIPT_HASH}  KaanUtil.ps1\n`,
    script: SCRIPT,
    redirectTo: 'https://objects.githubusercontent.com/signed/asset?sig=abc',
    contentsStatus: 200,
    runPs1: RUN_PS1,
    includeZip: true,
    includeOfflineZip: true,
    ...overrides,
  };
  cacheStore.clear();
}

const cacheStore = new Map();
globalThis.caches = {
  default: {
    async match(request) {
      const hit = cacheStore.get(request.url);
      return hit ? hit.clone() : undefined;
    },
    async put(request, response) {
      cacheStore.set(request.url, response.clone());
    },
  },
};

globalThis.fetch = async (input, init = {}) => {
  const url = typeof input === 'string' ? input : input.url;
  const headers = new Headers(init.headers || {});
  calls.push({ url, authorization: headers.get('Authorization'), redirect: init.redirect || 'follow' });
  const parsed = new URL(url);

  if (parsed.hostname === 'api.github.com') {
    if (headers.get('Authorization') !== `Bearer ${TOKEN}`) {
      return new Response('{"message":"Bad credentials"}', { status: 401 });
    }
    if (parsed.pathname === '/repos/sanjarkola-collab/KaanUtil/contents/run.ps1') {
      if (scenario.contentsStatus !== 200) {
        return new Response('{"message":"Not Found","documentation_url":"x"}', { status: scenario.contentsStatus });
      }
      return new Response(scenario.runPs1, { status: 200 });
    }
    if (parsed.pathname === '/repos/sanjarkola-collab/KaanUtil/releases/latest' || parsed.pathname.startsWith('/repos/sanjarkola-collab/KaanUtil/releases/tags/')) {
      if (scenario.releaseStatus !== 200) {
        return new Response(`{"message":"GitHub said no ${TOKEN}"}`, { status: scenario.releaseStatus });
      }
      const tag = parsed.pathname.includes('/tags/') ? decodeURIComponent(parsed.pathname.split('/tags/')[1]) : 'v26.10.13';
      const assets = [
        { name: 'KaanUtil.ps1', url: 'https://api.github.com/repos/sanjarkola-collab/KaanUtil/releases/assets/1' },
        { name: 'release-checksums.txt', url: 'https://api.github.com/repos/sanjarkola-collab/KaanUtil/releases/assets/2' },
      ];
      if (scenario.includeZip) {
        assets.push({ name: 'KaanUtil_Release.zip', url: 'https://api.github.com/repos/sanjarkola-collab/KaanUtil/releases/assets/3' });
      }
      if (scenario.includeOfflineZip) {
        assets.push({ name: 'KaanUtil_Offline_Assets.zip', url: 'https://api.github.com/repos/sanjarkola-collab/KaanUtil/releases/assets/4' });
      }
      return Response.json({
        tag_name: tag,
        assets,
      });
    }
    if (parsed.pathname.startsWith('/repos/sanjarkola-collab/KaanUtil/releases/assets/')) {
      const id = parsed.pathname.split('/').pop();
      return new Response(null, { status: 302, headers: { Location: `${scenario.redirectTo}&id=${id}` } });
    }
    return new Response('{}', { status: 404 });
  }

  if (parsed.hostname.endsWith('githubusercontent.com')) {
    if (parsed.searchParams.get('id') === '1') return new Response(scenario.script, { status: 200 });
    if (parsed.searchParams.get('id') === '2') return new Response(scenario.checksums, { status: 200 });
    if (parsed.searchParams.get('id') === '3') return new Response(ZIP, { status: 200 });
    if (parsed.searchParams.get('id') === '4') return new Response(OFFLINE_ZIP, { status: 200 });
  }
  return new Response('unexpected host', { status: 599 });
};

const baseEnv = { GITHUB_TOKEN: TOKEN, GITHUB_OWNER: 'sanjarkola-collab', GITHUB_REPO: 'KaanUtil', GITHUB_BRANCH: 'master' };

async function call(path, { method = 'GET', env = baseEnv } = {}) {
  const pending = [];
  const response = await worker.fetch(new Request(ORIGIN + path, { method }), env, { waitUntil: (p) => pending.push(p) });
  await Promise.all(pending);
  const bytes = Buffer.from(await response.arrayBuffer());
  const headerText = JSON.stringify([...response.headers]);
  return { response, bytes, text: bytes.toString('utf8'), headerText };
}

function leaked(result) {
  return result.text.includes(TOKEN) || result.headerText.includes(TOKEN) || result.text.includes('GitHub said no');
}

function tokenOnlyToGitHubApi() {
  return calls.every((c) => (c.authorization === null) || new URL(c.url).hostname === 'api.github.com');
}

if (process.argv[3] === '--emit-bootstrap') {
  resetScenario({ runPs1: await readFile(process.argv[4], 'utf8') });
  const env = process.argv[5] ? { ...baseEnv, ACCESS_KEY: process.argv[5] } : baseEnv;
  const path = process.argv[5] ? `/k/${process.argv[5]}/` : '/';
  const r = await call(path, { env });
  process.stdout.write(r.text);
  process.exit(r.response.status === 200 ? 0 : 1);
}

const cases = [];
function test(name, fn) { cases.push({ name, fn }); }

test('serves run.ps1 at / with its own address, latest ref, no byte order mark and five-minute caching', async () => {
  resetScenario();
  const r = await call('/');
  const expectedStart = `$env:KAANUTIL_DIST_BASE = '${ORIGIN}'\r\n$env:KAANUTIL_REF = 'latest'\r\n& ([scriptblock]::Create(@'\r\n#Requires`;
  return [
    r.response.status === 200,
    r.response.headers.get('Content-Type') === 'text/plain; charset=utf-8',
    r.response.headers.get('Cache-Control') === 'public, max-age=300',
    r.text.startsWith(expectedStart),
    r.text.endsWith("\r\n'@))\r\n"),
    !r.text.includes(BOM),
    !leaked(r),
    calls.some((c) => c.url.includes('/contents/run.ps1?ref=master')),
  ];
});

test("refuses a run.ps1 that would end the here-string early", async () => {
  resetScenario({ runPs1: "param()\n'@\nWrite-Host x\n" });
  const r = await call('/');
  return [r.response.status === 502, !leaked(r)];
});

test('serves the compiled script byte for byte with the release SHA-256 and version', async () => {
  resetScenario();
  const r = await call('/KaanUtil.ps1');
  return [
    r.response.status === 200,
    Buffer.compare(r.bytes, SCRIPT) === 0,
    r.response.headers.get('X-KaanUtil-SHA256') === SCRIPT_HASH,
    r.response.headers.get('X-KaanUtil-Version') === 'v26.10.13',
    r.response.headers.get('Cache-Control') === 'public, max-age=300',
    !leaked(r),
  ];
});

test('sends the token to api.github.com only, never to the pre-signed download address', async () => {
  resetScenario();
  await call('/KaanUtil.ps1');
  const assetCalls = calls.filter((c) => c.url.includes('/releases/assets/'));
  const signedCalls = calls.filter((c) => c.url.includes('githubusercontent.com'));
  return [
    tokenOnlyToGitHubApi(),
    assetCalls.length === 2 && assetCalls.every((c) => c.redirect === 'manual'),
    signedCalls.length === 2 && signedCalls.every((c) => c.authorization === null),
  ];
});

test('streams the package unchanged and names the release list value, leaving the check to run.ps1', async () => {
  resetScenario({ script: Buffer.from('tampered', 'utf8') });
  const r = await call('/KaanUtil.ps1');
  return [
    r.response.status === 200,
    r.text === 'tampered',
    r.response.headers.get('X-KaanUtil-SHA256') === SCRIPT_HASH,
    !leaked(r),
  ];
});

test('refuses to serve the package when the release list has no SHA-256 for it', async () => {
  resetScenario({ checksums: '# empty list\n' });
  const r = await call('/KaanUtil.ps1');
  return [r.response.status === 502, !leaked(r), r.response.headers.get('Cache-Control') === 'no-store'];
});

test('refuses a RELEASE_TAG setting that could break out of the PowerShell string', async () => {
  resetScenario();
  const r = await call('/', { env: { ...baseEnv, RELEASE_TAG: "v1'; calc; '" } });
  return [r.response.status === 500, !r.text.includes('calc'), calls.length === 0];
});

test('does not follow an asset redirect to a host outside GitHub', async () => {
  resetScenario({ redirectTo: 'https://evil.example.com/steal?x=1' });
  const r = await call('/KaanUtil.ps1');
  return [r.response.status === 502, !calls.some((c) => c.url.includes('evil.example.com')), !leaked(r)];
});

test('answers 404 when there is no release yet', async () => {
  resetScenario({ releaseStatus: 404 });
  const r = await call('/release-checksums.txt');
  return [r.response.status === 404, !leaked(r)];
});

test('hides GitHub errors, including a rejected token, behind a fixed message', async () => {
  resetScenario({ releaseStatus: 401 });
  const r = await call('/KaanUtil.ps1');
  return [r.response.status === 502, !leaked(r), r.text.startsWith('KaanUtil su anda alinamiyor')];
});

test('reports missing configuration without naming the token', async () => {
  resetScenario();
  const r = await call('/', { env: { ...baseEnv, GITHUB_TOKEN: '' } });
  return [r.response.status === 500, !leaked(r), calls.length === 0];
});

test('accepts only GET and HEAD, and HEAD has no body', async () => {
  resetScenario();
  const post = await call('/', { method: 'POST' });
  const head = await call('/KaanUtil.ps1', { method: 'HEAD' });
  return [post.response.status === 405, head.response.status === 200, head.bytes.length === 0, head.response.headers.get('X-KaanUtil-SHA256') === SCRIPT_HASH];
});

test('serves /health without calling GitHub', async () => {
  resetScenario();
  const r = await call('/health');
  return [r.response.status === 200, r.text === 'ok\n', calls.length === 0];
});

test('with ACCESS_KEY, answers 404 without the key or with a wrong one and puts the key into the address', async () => {
  resetScenario();
  const env = { ...baseEnv, ACCESS_KEY: 'k3y_Test-0123456789abcdefABCDEF' };
  const bare = await call('/', { env });
  const wrong = await call('/k/k3y_Test-0123456789abcdefABCDEX/', { env });
  const right = await call('/k/k3y_Test-0123456789abcdefABCDEF/', { env });
  const rightScript = await call('/k/k3y_Test-0123456789abcdefABCDEF/KaanUtil.ps1', { env });
  const rightChecksums = await call('/k/k3y_Test-0123456789abcdefABCDEF/release-checksums.txt', { env });
  const rightZip = await call('/k/k3y_Test-0123456789abcdefABCDEF/KaanUtil_Release.zip', { env });
  return [
    bare.response.status === 404,
    wrong.response.status === 404,
    right.response.status === 200,
    right.response.headers.get('Cache-Control') === 'private, max-age=300',
    right.text.startsWith(`$env:KAANUTIL_DIST_BASE = '${ORIGIN}/k/k3y_Test-0123456789abcdefABCDEF'`),
    rightScript.response.status === 200,
    rightScript.response.headers.get('Cache-Control') === 'private, max-age=300',
    rightChecksums.response.status === 200,
    rightChecksums.response.headers.get('Cache-Control') === 'private, max-age=300',
    rightZip.response.status === 200,
    rightZip.response.headers.get('Cache-Control') === 'private, max-age=300',
    cacheStore.size === 0,
  ];
});

test('rejects ACCESS_KEY containing Unicode smart quotes or non-URL-safe characters', async () => {
  resetScenario();
  const r = await call('/k/abc\u2019def/', { env: { ...baseEnv, ACCESS_KEY: 'abc\u2019def' } });
  return [r.response.status === 500, calls.length === 0];
});

test('serves a pinned release under /tag/<tag> and rejects a tag that is not one', async () => {
  resetScenario();
  const bootstrap = await call('/tag/v1.2.3/');
  const pinned = await call('/tag/v1.2.3/KaanUtil.ps1');
  const traversal = await call('/tag/..%2F..%2Fsecrets/KaanUtil.ps1');
  const quote = await call("/tag/v1'%3Bcalc/KaanUtil.ps1");
  return [
    bootstrap.text.includes("$env:KAANUTIL_REF = 'v1.2.3'"),
    calls.some((c) => c.url.includes('/contents/run.ps1?ref=v1.2.3')),
    pinned.response.headers.get('X-KaanUtil-Version') === 'v1.2.3',
    traversal.response.status === 404,
    quote.response.status === 404,
  ];
});

test('answers from the edge cache for five minutes instead of calling GitHub again', async () => {
  resetScenario();
  await call('/KaanUtil.ps1');
  const before = calls.length;
  const again = await call('/KaanUtil.ps1');
  return [before > 0, calls.length === before, again.response.status === 200, Buffer.compare(again.bytes, SCRIPT) === 0];
});

test('answers 404 for any other path', async () => {
  resetScenario();
  const r = await call('/.env');
  return [r.response.status === 404, calls.length === 0];
});

test('streams /KaanUtil_Release.zip byte for byte, supports HEAD, /tag/<tag>, and ACCESS_KEY', async () => {
  resetScenario();
  const r = await call('/KaanUtil_Release.zip');
  const head = await call('/KaanUtil_Release.zip', { method: 'HEAD' });
  const tagged = await call('/tag/v1.2.3/KaanUtil_Release.zip');
  const env = { ...baseEnv, ACCESS_KEY: 'k3y_Test-0123456789abcdefABCDEF' };
  const authed = await call('/k/k3y_Test-0123456789abcdefABCDEF/KaanUtil_Release.zip', { env });
  const signedCalls = calls.filter((c) => c.url.includes('githubusercontent.com'));
  return [
    r.response.status === 200,
    Buffer.compare(r.bytes, ZIP) === 0,
    r.response.headers.get('Content-Type') === 'application/zip',
    r.response.headers.get('Content-Disposition') === 'attachment; filename="KaanUtil_Release.zip"',
    r.response.headers.get('X-KaanUtil-Version') === 'v26.10.13',
    head.response.status === 200 && head.bytes.length === 0,
    tagged.response.status === 200 && tagged.response.headers.get('X-KaanUtil-Version') === 'v1.2.3',
    authed.response.status === 200 && Buffer.compare(authed.bytes, ZIP) === 0,
    tokenOnlyToGitHubApi(),
    signedCalls.every((c) => c.authorization === null),
    !leaked(r),
  ];
});

test('returns 404 for /KaanUtil_Release.zip on legacy releases while /KaanUtil.ps1 keeps working', async () => {
  resetScenario({ includeZip: false });
  const zipRes = await call('/KaanUtil_Release.zip');
  const scriptRes = await call('/KaanUtil.ps1');
  return [zipRes.response.status === 404, scriptRes.response.status === 200, !leaked(zipRes)];
});

test('streams /KaanUtil_Offline_Assets.zip byte for byte and supports /tag/<tag>', async () => {
  resetScenario();
  const r = await call('/KaanUtil_Offline_Assets.zip');
  const tagged = await call('/tag/v1.2.3/KaanUtil_Offline_Assets.zip');
  return [
    r.response.status === 200,
    Buffer.compare(r.bytes, OFFLINE_ZIP) === 0,
    r.response.headers.get('Content-Type') === 'application/zip',
    r.response.headers.get('Content-Disposition') === 'attachment; filename="KaanUtil_Offline_Assets.zip"',
    tagged.response.status === 200 && tagged.response.headers.get('X-KaanUtil-Version') === 'v1.2.3',
    !leaked(r),
  ];
});

for (const { name, fn } of cases) {
  let pass = false;
  let detail = '';
  try {
    const checks = await fn();
    pass = checks.every(Boolean);
    detail = checks.map((ok, index) => `${index + 1}:${ok ? 'ok' : 'FAIL'}`).join(' ');
  } catch (error) {
    detail = `threw ${error && error.stack}`;
  }
  console.log(JSON.stringify({ name, pass, detail }));
}
