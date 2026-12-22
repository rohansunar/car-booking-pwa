#!/usr/bin/env node
// Uploads the default vehicle image. Layouts without their own vehicle photo
// are served this file, so run it once per environment (and again to replace it).
//
// Usage:
//   SUPABASE_URL=<project url> SUPABASE_SERVICE_ROLE_KEY=<service role key> \
//     node supabase/scripts/upload-default-vehicle-image.mjs <path-to-jpeg>
//
// The key is read from the environment only; never commit it.

import { readFile, stat } from "node:fs/promises";
import { extname } from "node:path";
import { createClient } from "@supabase/supabase-js";

// Must match DEFAULT_VEHICLE_IMAGE_PATH in functions/_shared/vehicle-images.ts.
const BUCKET = "vehicle-layout-images";
const DEFAULT_PATH = "defaults/vehicle.jpg";
const MAX_BYTES = 5 * 1024 * 1024;
const JPEG_EXTENSIONS = new Set([".jpg", ".jpeg"]);

function fail(message) {
  console.error(`Error: ${message}`);
  process.exit(1);
}

const [, , filePath] = process.argv;
const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY } = process.env;
if (!filePath) fail("Pass the path to a JPEG image.");
if (!SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY)
  fail("Set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY.");
if (!JPEG_EXTENSIONS.has(extname(filePath).toLowerCase()))
  fail("The default image must be a .jpg or .jpeg file.");

const { size } = await stat(filePath).catch(() => fail(`Cannot read ${filePath}.`));
if (size === 0 || size > MAX_BYTES) fail("The image must be between 1 byte and 5 MB.");

const body = await readFile(filePath);
const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const { error } = await supabase.storage
  .from(BUCKET)
  .upload(DEFAULT_PATH, body, { contentType: "image/jpeg", upsert: true });
if (error) fail(`Upload failed: ${error.message}`);

const { data } = supabase.storage.from(BUCKET).getPublicUrl(DEFAULT_PATH);
console.log(`Default vehicle image uploaded to ${BUCKET}/${DEFAULT_PATH}`);
console.log(data.publicUrl);
