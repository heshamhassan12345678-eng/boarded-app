# Geometry tools and 3D shapes (step 5): design

Approved by the owner on 2026-12-07 ("yes exactly nothing is missing, start"). Calls marked
*builder's call* were proposed by the builder in that conversation or made while writing this down;
they are easy to change.

## Why

The concept sketch says "the ruler contains geometric tools", and the owner teaches maths on the
board. They want geometry tools that **behave like real ones**, laid on the page and drawn along,
the way a teacher uses a board ruler, set square, protractor and compass in front of the class. They
also want 3D shapes, which belong in the **Shapes panel**, not under the ruler.

## Goals

1. The ruler button opens a small panel: **Ruler, Protractor, Set square 45°, Set square 30°/60°,
   Compass**. Tapping one lays it in the middle of the visible page. Tapping it again in the panel,
   or the **×** on the tool, takes it away. Several can be on the page at once, one of each
   (*builder's call*).
2. Hands work as with real tools:
   - one finger (or the mouse, or the stylus) on a tool slides it;
   - two fingers on a tool turn it (and slide it), with the angle shown while turning;
   - turning clicks gently into 0°, 30°, 45°, 60°, 90° and their repeats round the circle
     (*builder's call*);
   - the pen or highlighter, or a finger starting **just outside an edge**, draws a perfectly
     straight line along that edge; the length shows while drawing (*builder's call*);
   - two fingers on the page away from the tools still move and zoom the board.
3. Tools lie on the page: they move and zoom with it. **1 cm on a tool = 40 page units = one square
   of the default squares paper**, so a measured length stays the same at any zoom and on any screen.
4. The tools:
   - **Ruler**: 30 cm long, cm and mm marks with numbers; both long edges draw.
   - **Set squares**: 45°-45°-90° (legs 15 cm) and 30°-60°-90° (short leg 10 cm, long leg ≈ 17.3
     cm). All three edges draw; the two legs have cm marks (*builder's call* for sizes).
   - **Protractor** (*builder's call*): a school half circle, radius 8 cm, marked 0–180° both ways
     (outer and inner scale), with a centre mark and the baseline. The straight edge draws lines;
     the curved edge draws arcs (the angle shows while drawing).
   - **Compass**: like a real one. The needle point stays where it is put; dragging the **pencil
     leg** opens or closes it (radius shown in cm); dragging the **handle** round draws an arc with
     the pencil in the pen's colour and thickness; a full turn draws a circle.
5. What is drawn is ordinary ink: a pen or highlighter stroke, undoable, erasable, selectable. The
   tools themselves are not part of the drawing: the erasers, select and eyedropper ignore them, and
   they are not saved (gone when the app closes) (*builder's call*).
6. They work the same on the board, in PDF mode and on both sides of the split screen.
7. **3D shapes** in the Shapes panel, in a new group *3D shapes*: cube, cuboid, cylinder, cone,
   sphere, square-based pyramid, triangular prism. Placed like any shape (drag a box, or tap for the
   standard size), shown in the usual textbook view, drawn as line drawings with **hidden edges
   dashed**. A **turn handle** on the selected 3D shape spins it in 3D and the dashed edges follow.
   Line colour, thickness, line style and fill work as for other shapes.

## Non-goals

- Measuring tools that read out an angle between two drawn lines, or snapping to drawn points.
- Saving tool positions with the board.
- Turning flat (2D) shapes; 3D shapes with lighting or shading beyond the plain fill.
- PowerPoint (I3) and M7 polish: the owner will change those first.

## Anti-goals (failure even if it "works")

- Drawing near a ruler that **does not** stay straight, or a straight line that leaves the edge.
- Two-finger zoom and move broken or surprising when no tool is under the fingers.
- A tool that hides the drawing under it (it must be see-through like clear plastic).
- Lag: moving or turning a tool, or drawing along it, must stay as smooth as drawing is now
  (docs/perf.md budgets); nothing may repaint while nothing moves.
- 3D drawings that are wrong as maths: a hidden edge drawn solid, or a visible one dashed.

## Constraints

- Flutter, the existing `DrawingSurface` (one surface per side, used by board and PDF).
- Light on resources: tools are painted in their own layer; the ink picture (`InkSnapshot`) is not
  redrawn when a tool moves.
- Palm rejection stays: once a stylus is used, fingers never draw, and touches are ignored while the
  stylus is down. Fingers can still move and turn tools.
- Boards: older versions must not break on new boards (they set unreadable boards aside, as now).

## Approaches considered

**Geometry tools**

| | Approach | Trade-off | Verdict |
|---|---|---|---|
| A | Tools as a layer on each drawing surface (page coordinates, not saved); strokes drawn along them are ordinary items | Erasers/select need no change; nothing to save or migrate; one place for gestures | **Chosen** |
| B | Tools as board items (saved, undoable) | Erasers, select, lasso, cuts, undo and the file format all have to learn to skip or handle them; a ruler would be undone with the ink | Rejected |
| C | Tools fixed to the screen (OneNote style) | Marks cannot match the page; lengths change with zoom | Rejected by the owner (zoom with the page) |

**3D shapes**

| | Approach | Trade-off | Verdict |
|---|---|---|---|
| A | New `ShapeKind`s with a stored view (yaw, pitch); drawn by projecting a 3D model, hidden edges from the faces facing away | Reuses select, move, resize, style, erasers and cuts of `ShapeItem`; exact hidden edges | **Chosen** |
| B | Fixed textbook drawings | Cannot turn | Rejected by the owner (turnable) |
| C | A separate 3D item type | Every tool would need a new case | Rejected |

## Design

### Geometry tools (`lib/geometry/`)

**Model.** `GeometryTool` (immutable): `kind`, `centre` (page coordinates) and `angle` (radians);
the compass instead has `pivot`, `radius` and `pencilAngle`. `GeometryTools` (a `ChangeNotifier`)
holds the tools on one surface: at most one of each kind. Shapes are defined in tool-local units of
cm and turned into page coordinates with `unitsPerCm`.

**Where they live.** One `GeometryTools` per board page (a tool stays on the page it was put on) and
one per open PDF, kept by `BoardScreen` in memory and passed to `DrawingSurface` as `geometry:`.
`unitsPerCm` is 40 on the board. On a PDF it is chosen so the tool measures the **printed page**:
`1000 / (first page width in points / 28.3465)` (the layout is 1000 units wide) (*builder's call*).

**Painting.** A `CustomPainter` above the ink and below the selection frame, repainted only when the
tools or the view change. Bodies are clear plastic: white at about 55% opacity with a thin grey
outline, dark marks and numbers, readable on dark pages too. Marks: tick paths built once per tool
in tool-local cm, drawn through the canvas transform; mm ticks are skipped when under 3 screen
pixels apart, numbers when they would overlap. Numbers are cached `TextPainter`s per tool.
The **×** is drawn at a fixed screen size (28 px circle) at one corner of each tool, as are the
labels shown while turning or drawing.

**Hit testing (pointer down).** In this order:
1. the × of a tool → remove it;
2. compass parts: pencil leg end (radius), handle (draw), the rest (move);
3. a **drawing edge zone**: with the pen or highlighter chosen, a stylus, mouse or (without palm
   rejection) finger whose distance to a drawing edge is at most 22 screen px outside or 8 px
   inside the body → *draw along* that edge;
4. inside a tool body → *move* (one pointer) and, when a second touch lands on the same tool,
   *turn* around the two fingers' middle (the angle follows the line between the fingers; no
   scaling);
5. anything else → the surface's normal handling (drawing, erasing, two-finger zoom...).

A second touch that lands **off** the tool while the first is moving it does not start a pinch;
two touches that both start off tools pinch as now.

**Drawing along an edge.** The pointer is projected onto the edge's line; the stroke runs from the
first projection to the current one, clamped to the edge's ends, offset outwards by half the line
width so the ink lies against the edge. The result is a 2-point `Stroke` (pen or highlighter, the
current colour and width, no pressure) added as one undo step on let-go. While drawing, a label
shows the length in cm with one decimal. On the protractor's curved edge the pointer is projected to
an angle around the centre; the stroke is an arc from the first angle to the current one (0–180°),
sampled every 1° (enough for the smooth curve to stay within half a pixel at any sensible zoom),
and the label shows the angle in degrees.

**Compass.** Drawn as two legs from a hinge with a handle on top; the needle leg ends at `pivot`,
the pencil leg at `pivot + radius * (cos, sin)(pencilAngle)`. Dragging the pencil end sets radius
(at least 0.5 cm, at most 20 cm) and angle; dragging the handle turns the pencil around the pivot
and draws: the arc goes from the angle where the turn started to the current one, both ways, at
most one full turn (a full turn makes a closed circle). Ink is the pen's colour and thickness (the
highlighter's when the highlighter is chosen). The label shows the radius while opening.

**Toolbar.** Tapping the ruler button opens the geometry panel (like the other panels) and leaves
the chosen tool as it is, so the pen is ready to draw along a ruler. The panel lists the five tools
with an "on the page" state; the ruler button shows as chosen while the panel is open.

### 3D shapes

**Kinds.** New `ShapeKind`s in a new `ShapeGroup.solids` ("3D shapes"): `cube3d`, `cuboid`,
`cylinder3d`, `cone`, `sphere`, `pyramid`, `prism`. (The existing flowchart `cube` and `cylinder`
stay as they are.)

**Model.** `ShapeItem` gains `turn` (yaw, pitch in degrees, null for flat shapes); 3D kinds default
to the textbook view: yaw 35°, pitch 20° (seen from a little above and to the right) (*builder's
call*). JSON: `"turn": [yaw, pitch]`.

**Drawing.** Each solid is a 3D model in a unit box: a list of faces (with outward normals) and
edges (polylines in 3D, each point with the faces it borders). Orthographic projection after
turning by yaw (around the vertical) and pitch (around the horizontal); the projected drawing is
fitted into the item's frame (`a`–`b`), stretched to fill it like other shapes. A point of an edge is
**visible** when any face it borders faces the viewer; runs of visible points are drawn in the
shape's line style, hidden runs dashed (dotted when the shape's own style is dashed). Curved solids:
the cylinder's and cone's side and caps are sampled (96 steps), and their silhouette lines (where
the side turns away) are added for the current view; the sphere is its outline circle plus the
equator, with its back half dashed. All seven solids are convex, so the outline is the convex hull of
the projected points, which is also the fill (and the hit area).

**Turning.** With a single 3D shape selected, a round turn handle sits above the selection frame.
Dragging it: left/right changes yaw (0.5° per screen px), up/down changes pitch (clamped to ±85°).
The change shows live and is one undo step on let-go.

**Board format.** Version 5 is written only when a page holds a 3D shape (otherwise 4, as now), so
boards without 3D shapes still open in 0.4.x; PDF notes follow the same rule.

## Testing

- Unit: edge projection and clamping; arc sampling; snap angles; compass radius limits; 3D visibility
  (a cube in the textbook view has exactly 3 hidden edges, the ones meeting at the back corner; a
  pyramid seen from above has none hidden; faces seen exactly edge-on count as facing away); fitted projection stays inside the frame; JSON
  round trip with and without `turn`; board version 4 vs 5.
- Widget: panel adds/removes tools; one finger moves, two fingers turn (angle label, snapping);
  pen near an edge draws a straight 2-point stroke against the edge; a finger near an edge after a
  stylus was used does not draw; two fingers off the tool still zoom; × removes; compass opens and
  draws a circle; tools in PDF mode and split screen; the turn handle turns a selected 3D shape with
  one undo step.
- Speed: painting all five tools at 100% and 400% zoom, measured like docs/perf.md; no repaint
  while idle.
- Screenshots for the README: the tools on a squares page with lines drawn along them; the 3D shapes
  group and turned shapes.

## Releases

*Builder's call:* **0.5.0** = the geometry tools; **0.5.1** = 3D shapes (moved to **0.6.1**: 0.5.1 became the owner's 2026-12-08 requests, 0.6.0 PowerPoint). Two releases so the tools
can be tried on the tablet sooner. PowerPoint moves to a later number.

## Left to the builder

Exact colours, mark lengths, fonts and label placement; the size of the drawing-edge zones; how far
a tool appears from the page centre when several are added; test and file layout.
