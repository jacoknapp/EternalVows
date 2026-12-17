#!/usr/bin/env bash
# Expand exact registry pins only within their compatible release line.
# Keep aliases, local packages and explicit major/range constraints intact.
set -euo pipefail
node --input-type=module <<'JS'
import fs from 'node:fs'
const pkg = JSON.parse(fs.readFileSync('package.json', 'utf8'))
for (const section of ['dependencies', 'devDependencies', 'optionalDependencies']) {
  for (const [name, spec] of Object.entries(pkg[section] ?? {})) {
    if (/^\d+\.\d+\.\d+$/.test(spec)) pkg[section][name] = '^' + spec
  }
}
fs.writeFileSync('package.json', JSON.stringify(pkg, null, 2) + '\n')
JS
npm update --package-lock-only --ignore-scripts --no-audit --no-fund --fetch-retries=3 --fetch-timeout=60000
