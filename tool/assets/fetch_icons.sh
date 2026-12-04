#!/usr/bin/env bash
# Fetch the Material Symbols icons the app uses (Outlined, FILL 0, wght 400, GRAD 0).
#   assets/icons/<alias>.svg   24 px optical size, used in the app
#   design/icons/<alias>.svg   48 px optical size, the same style as the PNGs in the original Assets folder
# Source: Google Fonts' Material Symbols (Apache 2.0).
set -euo pipefail
cd "$(dirname "$0")/../.."
ICONS=(
  arrow_selector_tool:select touch_app:hand lasso_select:lasso text_fields:text shapes:shapes
  line_end:arrow apps:more undo:undo redo:redo arrow_back:page_previous arrow_forward:page_next
  picture_as_pdf:pdf close:close calculate:calculator
)
mkdir -p assets/icons design/icons
for pair in "${ICONS[@]}"; do
  name=${pair%%:*}; alias=${pair##*:}
  for size in 24 48; do
    dir=assets/icons; [ "$size" = 48 ] && dir=design/icons
    url="https://fonts.gstatic.com/s/i/short-term/release/materialsymbolsoutlined/$name/default/${size}px.svg"
    curl -fsS --retry 3 --max-time 30 -o "$dir/$alias.svg" "$url"
  done
  echo "fetched $name -> $alias"
done
