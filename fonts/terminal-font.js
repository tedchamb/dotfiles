// Checks or sets the font of Terminal.app's default profile, the one new windows use, for the
// zsh prompt's Powerline glyphs: its segment arrows and git branch icon. Ghostty draws them
// itself, but Terminal needs a font that has them.
//
//   osascript -l JavaScript fonts/terminal-font.js check|set
//
// It prints one line of tab-separated fields: what it found or did, the profile's name, and
// the font the profile had. What it found or did is one of:
//   has      the font has the glyphs, so it's left alone
//   lacks    the font doesn't have them (check)
//   set      the font didn't have them, so the profile now uses MesloLGS NF, which
//            brew/Brewfile installs, at the same size (set)
//   missing  the font didn't have them, but MesloLGS NF isn't installed (set)
// Run it in Terminal.app: from another app, macOS asks whether that app may control Terminal.

ObjC.import('AppKit');

const meslo = 'MesloLGS-NF-Regular';
// U+E0A0 is the git branch icon, and U+E0B0 to U+E0B3 are the segment arrows.
const glyphs = [0xE0A0, 0xE0B0, 0xE0B1, 0xE0B2, 0xE0B3];

// A font that isn't installed has none of them. That includes SF Mono, Terminal's own font:
// it comes inside Terminal, so other apps don't have it.
function hasGlyphs(fontName) {
  const font = $.NSFont.fontWithNameSize(fontName, 12);
  return !font.isNil() && glyphs.every((glyph) => font.coveredCharacterSet.characterIsMember(glyph));
}

function run(argv) {
  const mode = argv[0];
  if (mode !== 'check' && mode !== 'set') {
    throw new Error('usage: osascript -l JavaScript terminal-font.js check|set');
  }
  const profile = Application('Terminal').defaultSettings();
  const font = profile.fontName();
  const result = (status) => [status, profile.name(), font].join('\t');
  if (hasGlyphs(font)) return result('has');
  if (mode === 'check') return result('lacks');
  if (!hasGlyphs(meslo)) return result('missing');
  const size = profile.fontSize();
  profile.fontName = meslo;
  profile.fontSize = size;
  return result('set');
}
