#!/usr/bin/env bash
# Fetch the Material Symbols icons the app uses (Rounded, FILL 0, wght 300, GRAD 0):
# rounded ends and a lighter line than the default (Outlined 400), which looked chunky.
#   assets/icons/<alias>.svg   24 px optical size, used in the app
#   design/icons/<alias>.svg   48 px optical size, for design work
# Source: Google Fonts' Material Symbols (Apache 2.0).
set -euo pipefail
cd "$(dirname "$0")/../.."
ICONS=(
  arrow_selector_tool:select touch_app:hand lasso_select:lasso text_fields:text shapes:shapes
  line_end:arrow more_horiz:more undo:undo redo:redo arrow_back:page_previous arrow_forward:page_next
  picture_as_pdf:pdf close:close calculate:calculator
  add:add colorize:eyedropper format_bold:bold format_italic:italic format_underlined:underline
  format_strikethrough:strike format_color_fill:fill arrow_right_alt:tip_end sync_alt:tip_both
  keyboard_arrow_up:size_up keyboard_arrow_down:size_down delete:delete content_copy:duplicate edit:edit
  hourglass_top:timer timer:stopwatch sticky_note_2:note add_photo_alternate:image
  person_search:picker casino:dice play_arrow:play pause:pause restart_alt:reset backspace:backspace
  check:check drag_indicator:drag palette:palette vertical_split:split swap_horiz:swap draw:board folder_open:folder speed:speed search:search grid_on:background
  straighten:ruler readiness_score:protractor square_foot:set_square architecture:compass
  bug_report:report fullscreen:fullscreen fullscreen_exit:fullscreen_exit
)
mkdir -p assets/icons design/icons
for pair in "${ICONS[@]}"; do
  name=${pair%%:*}; alias=${pair##*:}
  for size in 24 48; do
    dir=assets/icons; [ "$size" = 48 ] && dir=design/icons
    url="https://fonts.gstatic.com/s/i/short-term/release/materialsymbolsrounded/$name/wght300/${size}px.svg"
    curl -fsS --retry 3 --max-time 30 -o "$dir/$alias.svg" "$url"
  done
  echo "fetched $name -> $alias"
done
