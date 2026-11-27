/* global console, process, fetch */
/**
 * End-to-end backend smoke test:
 * GET /health -> GET /formats -> POST /uploads/sign -> PUT signed URL
 * -> POST /jobs -> poll GET /jobs/{id} -> download & verify bytes.
 */

const API_URL = (process.env.NEXT_PUBLIC_API_URL || 'http://localhost:8000').replace(/\/+$/, '');

// Minimal valid 1x1 transparent PNG (67 bytes)
const TINY_PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  'base64',
);

async function main() {
  console.log(`[smoke] Testing backend at ${API_URL}`);

  const healthRes = await fetch(`${API_URL}/health`);
  if (!healthRes.ok) {
    throw new Error(`/health failed with status ${healthRes.status}`);
  }
  console.log('[smoke] /health OK:', await healthRes.json());

  const formatsRes = await fetch(`${API_URL}/formats`);
  if (!formatsRes.ok) {
    throw new Error(`/formats failed with status ${formatsRes.status}`);
  }
  const formatsJson = await formatsRes.json();
  const pairsCount = Array.isArray(formatsJson)
    ? formatsJson.length
    : Array.isArray(formatsJson?.pairs)
      ? formatsJson.pairs.length
      : Array.isArray(formatsJson?.formats)
        ? formatsJson.formats.length
        : 0;
  console.log(`[smoke] /formats OK (${pairsCount} pairs)`);

  const signRes = await fetch(`${API_URL}/uploads/sign`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      filename: 'smoke-test.png',
      size_bytes: TINY_PNG.length,
    }),
  });
  if (!signRes.ok) {
    throw new Error(`/uploads/sign failed (${signRes.status}): ${await signRes.text()}`);
  }
  const signed = await signRes.json();
  console.log('[smoke] /uploads/sign OK:', signed.object_path);

  const putRes = await fetch(signed.upload_url, {
    method: 'PUT',
    headers: { 'Content-Type': 'image/png' },
    body: TINY_PNG,
  });
  if (!putRes.ok) {
    throw new Error(`Signed PUT failed (${putRes.status}): ${await putRes.text()}`);
  }
  console.log('[smoke] Direct storage PUT OK');

  const jobRes = await fetch(`${API_URL}/jobs`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      input_path: signed.object_path,
      original_filename: 'smoke-test.png',
      size_bytes: TINY_PNG.length,
      target_format: 'jpg',
    }),
  });
  if (!jobRes.ok) {
    throw new Error(`/jobs failed (${jobRes.status}): ${await jobRes.text()}`);
  }
  const created = await jobRes.json();
  console.log('[smoke] /jobs created:', created.id);

  let job = created;
  const deadline = Date.now() + 60_000;
  while (Date.now() < deadline) {
    const pollRes = await fetch(`${API_URL}/jobs/${created.id}`);
    if (!pollRes.ok) {
      throw new Error(`/jobs/${created.id} poll failed (${pollRes.status})`);
    }
    job = await pollRes.json();
    if (job.status === 'done') break;
    if (job.status === 'failed' || job.status === 'expired') {
      throw new Error(`Job ${created.id} ended with ${job.status}: ${job.error_message}`);
    }
    await new Promise((r) => setTimeout(r, 1500));
  }

  if (job.status !== 'done' || !job.download_url) {
    throw new Error(`Job did not finish in time (last status: ${job.status})`);
  }

  const dlRes = await fetch(job.download_url);
  if (!dlRes.ok) {
    throw new Error(`Download failed (${dlRes.status})`);
  }
  const outBytes = new Uint8Array(await dlRes.arrayBuffer());
  if (outBytes.length === 0) {
    throw new Error('Downloaded output file was 0 bytes');
  }

  console.log(`[smoke] PASS: Downloaded ${outBytes.length} bytes from ${job.download_url}`);
}

main().catch((err) => {
  console.error('[smoke] FAIL:', err.message);
  process.exit(1);
});
