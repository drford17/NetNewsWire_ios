// App Store Connect API helper for CI signing (no Xcode account needed).
//   node ci/asc.mjs setup    → bundle IDs + capabilities, temporary distribution certificate, App Store profiles
//   node ci/asc.mjs cleanup  → delete the profiles and revoke the temporary certificate
//   node ci/asc.mjs status   → latest builds (processing, compliance, groups); hands ready builds to every internal group
// Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_FILE, TEAM_ID, BUNDLE_PREFIX (default at.dford), WORK (default /tmp/sign)
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const KID = process.env.ASC_KEY_ID.trim(), ISS = process.env.ASC_ISSUER_ID.trim();
const KEY = fs.readFileSync(process.env.ASC_KEY_FILE, 'utf8');
const PREFIX = process.env.BUNDLE_PREFIX || 'at.dford';
const WORK = process.env.WORK || '/tmp/sign';
const APP = `${PREFIX}.NetNewsWire.iOS`;
const APP_GROUP = `group.${APP}`;
const TARGETS = [
  { id: APP, name: 'News', caps: ['APP_GROUPS'] },
  { id: `${APP}.SpringboardWidgets`, name: 'News Widgets', caps: ['APP_GROUPS'] },
  { id: `${APP}.Share-Extension`, name: 'News Share', caps: ['APP_GROUPS'] },
];
fs.mkdirSync(WORK, { recursive: true });

function jwt() {
  const b = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const h = b({ alg: 'ES256', kid: KID, typ: 'JWT' }), c = b({ iss: ISS, iat: now, exp: now + 900, aud: 'appstoreconnect-v1' });
  const s = crypto.sign('sha256', Buffer.from(`${h}.${c}`), { key: KEY, dsaEncoding: 'ieee-p1363' }).toString('base64url');
  return `${h}.${c}.${s}`;
}
async function api(method, p, body) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${p}`, {
    method, headers: { Authorization: `Bearer ${jwt()}`, 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined,
  });
  const t = await r.text(); let j = {}; try { j = t ? JSON.parse(t) : {}; } catch { /* empty */ }
  if (!r.ok) {
    const msg = (j.errors || []).map((e) => `${e.code}: ${e.detail || e.title}`).join(' | ') || t.slice(0, 300);
    const err = new Error(`${method} ${p.split('?')[0]} → HTTP ${r.status} ${msg}`); err.status = r.status; err.body = j; throw err;
  }
  return j;
}
const sh = (cmd, args, opts = {}) => execFileSync(cmd, args, { stdio: ['ignore', 'pipe', 'pipe'], ...opts }).toString();

async function ensureBundle(t) {
  const q = await api('GET', `/v1/bundleIds?filter[identifier]=${t.id}&filter[platform]=IOS&limit=5`);
  let b = (q.data || []).find((x) => x.attributes.identifier === t.id);
  if (!b) {
    b = (await api('POST', '/v1/bundleIds', { data: { type: 'bundleIds', attributes: { identifier: t.id, name: t.name, platform: 'IOS' } } })).data;
    console.log(`registered bundle ID ${t.id}`);
  }
  const caps = await api('GET', `/v1/bundleIds/${b.id}/bundleIdCapabilities`);
  const have = new Set((caps.data || []).map((c) => c.attributes.capabilityType));
  for (const cap of t.caps) {
    if (have.has(cap)) continue;
    try {
      await api('POST', '/v1/bundleIdCapabilities', { data: { type: 'bundleIdCapabilities', attributes: { capabilityType: cap },
        relationships: { bundleId: { data: { type: 'bundleIds', id: b.id } } } } });
      console.log(`  + ${cap} on ${t.id}`);
    } catch (e) { console.log(`  ! ${cap} on ${t.id}: ${e.message}`); }
  }
  return b.id;
}

async function setup() {
  const bundleIds = {};
  for (const t of TARGETS) bundleIds[t.id] = await ensureBundle(t);

  // temporary Apple Distribution certificate from a fresh CSR
  sh('openssl', ['req', '-new', '-newkey', 'rsa:2048', '-nodes', '-keyout', `${WORK}/dist.key`, '-out', `${WORK}/dist.csr`, '-subj', '/CN=news CI/O=news/C=AT']);
  const csr = fs.readFileSync(`${WORK}/dist.csr`, 'utf8');
  let cert;
  try {
    cert = (await api('POST', '/v1/certificates', { data: { type: 'certificates', attributes: { certificateType: 'DISTRIBUTION', csrContent: csr } } })).data;
  } catch (e) {
    if (/limit|maximum|already have/i.test(e.message)) {
      // too many distribution certificates: revoke old CI ones (ours are named "news CI")
      const all = await api('GET', '/v1/certificates?filter[certificateType]=DISTRIBUTION&limit=20');
      for (const c of all.data || []) if (/news CI/.test(c.attributes.name || '') || /news CI/.test(c.attributes.displayName || '')) await api('DELETE', `/v1/certificates/${c.id}`);
      cert = (await api('POST', '/v1/certificates', { data: { type: 'certificates', attributes: { certificateType: 'DISTRIBUTION', csrContent: csr } } })).data;
    } else throw e;
  }
  fs.writeFileSync(`${WORK}/dist.cer`, Buffer.from(cert.attributes.certificateContent, 'base64'));
  sh('openssl', ['x509', '-inform', 'DER', '-in', `${WORK}/dist.cer`, '-out', `${WORK}/dist.pem`]);
  // macOS's `security import` only reads the classic PKCS#12 (3DES + SHA-1 MAC); OpenSSL 3 / newer runners default
  // to AES and a SHA-256 MAC ("MAC verification failed"). Spelled out, this works with OpenSSL and LibreSSL alike.
  const classic = ['-keypbe', 'PBE-SHA1-3DES', '-certpbe', 'PBE-SHA1-3DES', '-macalg', 'sha1'];
  sh('openssl', ['pkcs12', '-export', ...classic, '-inkey', `${WORK}/dist.key`, '-in', `${WORK}/dist.pem`, '-out', `${WORK}/dist.p12`, '-passout', 'pass:kickci']);
  console.log(`certificate ${cert.id} (${cert.attributes.name || 'Apple Distribution'}) expires ${cert.attributes.expirationDate}`);

  const profiles = {}, profileIds = [];
  const dir = path.join(process.env.HOME, 'Library/MobileDevice/Provisioning Profiles');
  const dir2 = path.join(process.env.HOME, 'Library/Developer/Xcode/UserData/Provisioning Profiles');
  fs.mkdirSync(dir, { recursive: true }); fs.mkdirSync(dir2, { recursive: true });
  for (const t of TARGETS) {
    const name = `news CI ${t.id} ${Date.now()}`;
    const p = (await api('POST', '/v1/profiles', { data: { type: 'profiles', attributes: { name, profileType: 'IOS_APP_STORE' },
      relationships: { bundleId: { data: { type: 'bundleIds', id: bundleIds[t.id] } }, certificates: { data: [{ type: 'certificates', id: cert.id }] } } } })).data;
    const file = `${p.attributes.uuid}.mobileprovision`;
    const bin = Buffer.from(p.attributes.profileContent, 'base64');
    fs.writeFileSync(path.join(dir, file), bin); fs.writeFileSync(path.join(dir2, file), bin);
    // check the App Group made it into the profile (App Groups can't be assigned through the API)
    let ents = '';
    try { fs.writeFileSync(`${WORK}/p.mobileprovision`, bin); ents = sh('security', ['cms', '-D', '-i', `${WORK}/p.mobileprovision`]); } catch { /* not macOS */ }
    const hasGroup = ents.includes(APP_GROUP), needsGroup = t.caps.includes('APP_GROUPS');
    console.log(`profile ${name} → ${p.attributes.uuid}${ents && needsGroup ? (hasGroup ? ` · ${APP_GROUP} ✓` : ` · ${APP_GROUP} MISSING`) : ''}`);
    if (ents && needsGroup && !hasGroup) {
      console.log(`::error::App Group ${APP_GROUP} is not assigned to ${t.id}. developer.apple.com → Identifiers → App Groups → + "${APP_GROUP}", then Identifiers → ${t.id} → App Groups → Configure → tick it. Re-run.`);
      profiles.__missingGroup = true;
    }
    profiles[t.id] = name; profileIds.push(p.id);
  }
  fs.writeFileSync(`${WORK}/state.json`, JSON.stringify({ certId: cert.id, profileIds, profiles }));
  // env for later steps
  const out = process.env.GITHUB_ENV;
  if (out) fs.appendFileSync(out, `PROFILE_APP=${profiles[TARGETS[0].id]}\nPROFILE_WIDGET=${profiles[TARGETS[1].id]}\nPROFILE_SHARE=${profiles[TARGETS[2].id]}\nP12=${WORK}/dist.p12\n`);
  if (profiles.__missingGroup) process.exit(2);
}

async function cleanup() {
  let s; try { s = JSON.parse(fs.readFileSync(`${WORK}/state.json`, 'utf8')); } catch { return console.log('nothing to clean'); }
  for (const id of s.profileIds || []) await api('DELETE', `/v1/profiles/${id}`).then(() => console.log(`deleted profile ${id}`)).catch((e) => console.log(e.message));
  // revoking an App Store distribution certificate does not affect builds already uploaded to TestFlight
  if (s.certId) await api('DELETE', `/v1/certificates/${s.certId}`).then(() => console.log(`revoked certificate ${s.certId}`)).catch((e) => console.log(e.message));
}

async function status() {
  const apps = await api('GET', `/v1/apps?filter[bundleId]=${APP}&limit=1`);
  const app = apps.data?.[0]; if (!app) throw new Error(`no App Store Connect app for ${APP}`);
  console.log(`app ${app.attributes.name} (${app.id})`);
  const groups = (await api('GET', `/v1/apps/${app.id}/betaGroups?limit=20`)).data || [];
  for (const g of groups) {
    const testers = await api('GET', `/v1/betaGroups/${g.id}/betaTesters?limit=20`).catch(() => ({ data: [] }));
    console.log(`group "${g.attributes.name}" internal=${g.attributes.isInternalGroup} allBuilds=${g.attributes.hasAccessToAllBuilds} testers=${(testers.data || []).length}`);
  }
  const builds = (await api('GET', `/v1/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=8&include=buildBetaDetail,preReleaseVersion`));
  const inc = Object.fromEntries((builds.included || []).map((x) => [`${x.type}/${x.id}`, x]));
  for (const b of builds.data || []) {
    const a = b.attributes, det = inc[`buildBetaDetails/${b.relationships?.buildBetaDetail?.data?.id}`]?.attributes || {};
    const ver = inc[`preReleaseVersions/${b.relationships?.preReleaseVersion?.data?.id}`]?.attributes?.version || '?';
    const inGroups = ((await api('GET', `/v1/builds/${b.id}/betaGroups`).catch(() => ({ data: [] }))).data || []).map((g) => g.attributes?.name || g.id);
    console.log(`build ${ver} (${a.version}) uploaded ${a.uploadedDate} state=${a.processingState} expired=${a.expired} encryption=${a.usesNonExemptEncryption} internal=${det.internalBuildState} groups=[${inGroups.join(', ')}]`);
    if (a.processingState !== 'VALID' || a.expired) continue;
    if (a.usesNonExemptEncryption == null) {
      await api('PATCH', `/v1/builds/${b.id}`, { data: { type: 'builds', id: b.id, attributes: { usesNonExemptEncryption: false } } })
        .then(() => console.log('  → export compliance set (no encryption)')).catch((e) => console.log(`  ! ${e.message}`));
    }
    for (const g of groups.filter((x) => x.attributes.isInternalGroup && !x.attributes.hasAccessToAllBuilds)) {
      if (inGroups.includes(g.attributes.name)) continue;
      await api('POST', `/v1/betaGroups/${g.id}/relationships/builds`, { data: [{ type: 'builds', id: b.id }] })
        .then(() => console.log(`  → added to group "${g.attributes.name}"`)).catch((e) => console.log(`  ! ${e.message}`));
    }
  }
}

/** polls until build <number> shows up in App Store Connect (any processing state), max 20 min */
async function waitFor(number) {
  const app = (await api('GET', `/v1/apps?filter[bundleId]=${APP}&limit=1`)).data?.[0];
  if (!app) throw new Error('app not found');
  for (let i = 0; i < 40; i++) {
    const b = (await api('GET', `/v1/builds?filter[app]=${app.id}&filter[version]=${number}&limit=1`)).data?.[0];
    if (b) { console.log(`build ${number} is at Apple: ${b.attributes.processingState}`); return; }
    await new Promise((r) => setTimeout(r, 30e3));
  }
  throw new Error(`build ${number} did not arrive at App Store Connect within 20 min – Apple dropped the upload, run testflight again`);
}

/** Apple's upload log (buildUploads, ASC API 4.x): state and errors per delivery – shows why an upload was dropped */
async function uploads() {
  const app = (await api('GET', `/v1/apps?filter[bundleId]=${APP}&limit=1`)).data?.[0];
  if (!app) throw new Error('app not found');
  try {
    const r = await api('GET', `/v1/apps/${app.id}/buildUploads?limit=8&sort=-uploadedDate`);
    for (const u of r.data || []) {
      const a = u.attributes || {};
      console.log(`upload ${a.cfBundleShortVersionString || ''} (${a.cfBundleVersion || '?'}) ${a.uploadedDate || a.createdDate || ''} state=${JSON.stringify(a.state)}`);
    }
  } catch (e) { console.log(`buildUploads: ${e.message}`); }
}

const cmd = process.argv[2];
(cmd === 'setup' ? setup() : cmd === 'cleanup' ? cleanup() : cmd === 'status' ? status().then(uploads) : cmd === 'wait' ? waitFor(process.argv[3]) : Promise.reject(new Error('setup|cleanup|status|wait')))
  .catch((e) => { console.error(`::error::${e.message}`); process.exit(1); });
