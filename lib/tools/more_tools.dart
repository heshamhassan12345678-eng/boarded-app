/// The tools in the 3-dot menu.
enum MoreTool {
  calculator('Calculator', 'calculator'),
  timer('Timer', 'timer'),
  stopwatch('Stopwatch', 'stopwatch'),
  note('Sticky note', 'note'),
  image('Insert image', 'image'),
  picker('Random name', 'picker'),
  dice('Dice', 'dice');

  const MoreTool(this.label, this.icon);

  final String label;
  final String icon;
}
