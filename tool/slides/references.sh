#!/usr/bin/env bash
# Draws every test deck with LibreOffice, one PNG per slide (96 dpi), for
# tool/slides/fidelity_test.dart to compare Boarded's slides with.
#   bash tool/slides/references.sh [out-dir]
# Needs LibreOffice Impress, poppler-utils (pdftoppm) and Carlito (the font
# made to Calibri's widths). Used in CI only; never shipped with the app.
set -euo pipefail
out="${1:-build/slides-reference}"
mkdir -p "$out/pdf"
for deck in test/slides/data/*.pptx; do
  soffice --headless --convert-to pdf --outdir "$out/pdf" "$deck" >/dev/null
done
for pdf in "$out"/pdf/*.pdf; do
  name="$(basename "$pdf" .pdf)"
  pdftoppm -r 96 -png "$pdf" "$out/$name"
done
ls "$out"/*.png | wc -l
