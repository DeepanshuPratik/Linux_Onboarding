/****************************************************************************************
 * Copyright (c) 2023 Deepanshu Pratik <deepanshu.pratik@gmail.com>                     *
 *                                                                                      *
 * This program is free software; you can redistribute it and/or modify it under        *
 * the terms of the Apache License as published by the Free Software                    *
 * Foundation; either version 2 of the License, or (at your option) any later           *
 * version.                                                                             *
 *                                                                                      *
 * This program is distributed in the hope that it will be useful, but WITHOUT ANY      *
 * WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A      *
 * PARTICULAR PURPOSE. See the Apache License for more details.                         *
 *                                                                                      *
 * You should have received a copy of the Apache License along with this program.       *
 *  If not, see <http://www.apache.org/licenses/>.                                      *
 ****************************************************************************************/
namespace linux_onboarding {

  /**
   * Translation between the three ways a keybinding is written down here.
   *
   * Workflow JSON carries a remontoire spec ("<><Shift> Enter"); a window
   * manager wants a bindsym spec ("Mod4+Shift+Return"); the user wants to read
   * something with the brackets stripped out. None of that is desktop-specific
   * — it is string and table work that every platform under src/platforms/ does
   * identically — so it lives here rather than being owned by any one of them.
   *
   * Pure functions with no session state, deliberately: --check-workflows calls
   * these with no display connection at all.
   */
  public class KeySpec {

    public string format_spec (string raw_keybinding) {
        // TODO: this won't work for keybindings with < > characters
        return raw_keybinding
                .replace ("<", "")
                .replace (">", " ")
                .replace ("  ", " ");
    }
    /**
     * The shortcut as the user should read it: "Super + Shift + Enter".
     *
     * This used to strip the angle brackets and leave everything else alone,
     * which was fine for every modifier that has a name in the spec and wrong
     * for the one that does not. Super is written "<>" — deliberately empty
     * between the brackets — so stripping them turned the modifier that starts
     * almost every shortcut in the shipped workflows into two spaces, and the
     * practice page asked the user to press "   Enter".
     *
     * Forgiving where format_spec_for_mode is strict, and for the opposite
     * reason. That method writes a line into the user's window-manager config,
     * so an unrecognised modifier has to be a refusal; this one only puts words
     * on a label, where refusing means showing nothing and the user cannot act
     * on nothing. An unknown token is therefore displayed verbatim, and an
     * unparseable spec falls back to its own text with the brackets removed.
     */
    public string format_spec_display (string raw_keybinding) {
        var parts = new StringBuilder ();
        string remaining = raw_keybinding;

        while (remaining.has_prefix ("<")) {
            int close = remaining.index_of (">");
            if (close < 0) return strip_brackets (raw_keybinding);   // malformed

            string tok = remaining.slice (1, close);
            if (parts.len > 0) parts.append (" + ");
            parts.append (modifier_display_name (tok));
            remaining = remaining.slice (close + 1, remaining.length);
        }

        remaining = remaining.strip ();
        if (remaining.length == 0) return parts.str.length > 0
            ? parts.str
            : strip_brackets (raw_keybinding);

        if (parts.len > 0) parts.append (" + ");
        parts.append (key_display_name (remaining));
        return parts.str;
    }

    /**
     * A bare "<>" and the FontAwesome glyph U+F17A are both Super. The glyph is
     * detected by its first byte being non-ASCII, the same test the mode parser
     * uses — a font that lacks it would otherwise render the modifier as a
     * missing-glyph box, which is no more visible than the two spaces this
     * replaced.
     */
    private string modifier_display_name (string tok) {
        if (tok.length == 0 || (uint8) tok[0] > 127) return "Super";
        switch (tok) {
            case "Shift": return "Shift";
            case "Alt":   return "Alt";
            case "Ctrl":  return "Ctrl";
            case "CAPS":  return "Caps Lock";
            default:      return tok;   // unrecognised: show it rather than lose it
        }
    }

    /** Key caps are uppercase; everything longer is the author's own wording. */
    private string key_display_name (string key) {
        if (key.length == 1 && key[0].isalpha ()) return key.up ();
        return key;
    }

    private string strip_brackets (string raw) {
        return raw.replace ("<", " ").replace (">", " ").strip ();
    }

    public string format_spec_for_mode (string raw_keybinding) {
        // Opaque IDs like "Session_25" contain no angle brackets — skip.
        if (!raw_keybinding.contains ("<")) return "";

        // Parse remontoire format: zero or more <modifier> tokens followed
        // by a space and the key name.
        // e.g. "<Super> Enter"     -> "Mod4+Return"
        //      "<Super><Shift> Enter" -> "Mod4+Shift+Return"
        //      "<Super> 2"         -> "Mod4+2"
        //
        // IMPORTANT: in the JSON the Super key is stored as <U+F17A> — a
        // 3-byte FontAwesome glyph (0xEF 0x85 0xBA), not the literal two-char
        // "<>".  So index_of(">") returns 4 for that token, not 1.
        // We detect the Super token by checking whether the first byte of tok
        // is non-ASCII (> 0x7F), which uniquely identifies the icon glyph.
        var mods = new StringBuilder ();
        string remaining = raw_keybinding;

        // Consume leading modifier tokens of the form <...>.
        //
        // A modifier that is unrecognised (an ASCII token other than Shift/Alt/
        // Ctrl/CAPS) is a parse failure of the input, not a "do nothing" case.
        // The old behaviour was to silently drop the modifier and continue, so
        // `<Super> Enter` came out as `Enter` and a third-party workflow bound
        // it to the wrong keys. Worse, a malformed spec like `<Shift` (no
        // closing '>') would slip through and emit a literal `<Shift` that sway
        // rejects, and one rejected line invalidates the whole generated mode
        // block — every workflow's bindings silently disabled by a single bad
        // step. So both cases now bail with "".
        while (remaining.has_prefix ("<")) {
            int close = remaining.index_of (">");
            if (close < 0) return "";  // malformed — no closing '>'

            string tok = remaining.slice (1, close);

            if      (tok == "Shift")  mods.append ("Shift+");
            else if (tok == "Alt")    mods.append ("Mod1+");
            else if (tok == "Ctrl")   mods.append ("Control+");
            else if (tok == "CAPS")   mods.append ("Lock+");
            else if (tok.length == 0 || (uint8) tok[0] > 127)
                                      mods.append ("Mod4+");  // bare <> or Super icon
            else return "";            // unrecognised ASCII modifier — reject

            remaining = remaining.slice (close + 1, remaining.length);
        }

        // Skip the single space that separates modifiers from the key name.
        if (remaining.has_prefix (" "))
            remaining = remaining.slice (1, remaining.length);

        if (remaining.length == 0) return "";

        string keysym = to_keysym (remaining);
        // to_keysym returns its input unchanged for an unknown key, so a
        // garbage tail like `\` (backslash inside JSON) or a leading whitespace
        // is the user's data going straight into the config. Reject anything
        // that is not a printable keysym shape here rather than writing it
        // through to a file the WM will execute.
        if (!is_safe_keysym_shape (keysym)) return "";

        return drop_redundant_shift (mods.str, keysym) + keysym;
    }

    /**
     * Whether a window manager's binding event is the press a spec such as
     * "Control+Mod1+Right" describes. Every modifier has to be held and no
     * other may be.
     *
     * Names are compared loosely because the two window managers disagree with
     * each other and with their own config syntax: for the same `Control`
     * binding sway reports "Control" and i3 reports "ctrl".
     */
    public bool matches_event (string expected, string symbol, string[] held) {
        var parts = expected.split ("+");
        int count = parts.length - 1;
        if (symbol.down () != parts[count].down ()) return false;
        if (held.length != count) return false;

        for (int i = 0; i < count; i++) {
            bool found = false;
            foreach (var modifier in held) {
                if (modifier_id (modifier) == modifier_id (parts[i])) { found = true; break; }
            }
            if (!found) return false;
        }
        return true;
    }

    private string modifier_id (string name) {
        var id = name.down ();
        return id == "ctrl" ? "control" : id;
    }

    /**
     * Removes `Shift+` from the modifier list when the key is a symbol that
     * only exists because Shift was held.
     *
     * Not cosmetic — without this the binding matches nothing. A window manager
     * resolves a press two ways: the **raw** keysym with the modifiers as held,
     * and the **translated** keysym with Shift consumed where Shift is what
     * produced the symbol. Pressing Super+Shift+/ is therefore raw `slash` with
     * Shift held, and translated `question` with no Shift. `Mod4+Shift+question`
     * matches neither: the raw lookup has the wrong keysym, and the translated
     * lookup has no Shift to give it. The binding is silently dead.
     *
     * A letter or a named key is the opposite case and must keep its Shift:
     * Shift+f is raw `f` with Shift held, which is what `Mod4+Shift+f` matches.
     * So this drops Shift for shift-only symbols and nothing else.
     *
     * Found from a real report: the Regolith keybinding viewer step never fired.
     * Regolith's own sway config binds `$mod+question` — correctly, without
     * Shift — while the comment above it, which is where workflow authors take
     * their key_id from, reads `<><Shift> ?`. Both spellings describe the same
     * physical press; only one of them is a binding that works.
     *
     * The set below is the US layout, like every other table in this file. On a
     * layout where these symbols are typed without Shift, an author writes them
     * without Shift and never reaches this.
     */
    private string drop_redundant_shift (string mods, string keysym) {
        if (!mods.contains ("Shift+")) return mods;
        return needs_shift_to_type (keysym) ? mods.replace ("Shift+", "") : mods;
    }

    /** Keysyms that exist only on the shifted level of a US keyboard. */
    private bool needs_shift_to_type (string keysym) {
        switch (keysym) {
            case "question":     case "exclam":       case "at":
            case "numbersign":   case "dollar":       case "percent":
            case "asciicircum":  case "ampersand":    case "asterisk":
            case "parenleft":    case "parenright":   case "underscore":
            case "plus":         case "braceleft":    case "braceright":
            case "bar":          case "colon":        case "quotedbl":
            case "less":         case "greater":      case "asciitilde":
                return true;
            default:
                return false;
        }
    }

    /**
     * The shape sway will accept in a `bindsym` line. Whitelisting the set of
     * characters that can appear in a key name is the second half of the
     * sanitiser — the first half is the parser not emitting a wrong answer, and
     * the third is the wrapping code refusing to write a line that contains
     * `}` or a newline. Together they are what stops a marketplace-supplied
     * `key_id` from terminating the mode block and injecting arbitrary sway
     * config into the user's `config.d`.
     *
     * Alphanumerics, the same set of punctuation that appears in the table
     * itself (`+`, `-`), and a handful of names that the rest of the code
     * passes through verbatim. Spaces and newlines are deliberately not on the
     * list: a `key_id` containing one of those is a parse error upstream, not
     * something to write through.
     */
    internal static bool is_safe_keysym_shape (string keysym) {
        if (keysym.length == 0) return false;
        for (int i = 0; i < keysym.length; i++) {
            char c = keysym[i];
            bool ok = (c >= 'a' && c <= 'z')
                   || (c >= 'A' && c <= 'Z')
                   || (c >= '0' && c <= '9')
                   || c == '+' || c == '-' || c == '_';
            if (!ok) return false;
        }
        return true;
    }

    /**
     * Maps a remontoire key name to the X11 keysym name a window manager will
     * accept in a bindsym.
     *
     * These are not interchangeable: sway rejects "bindsym Mod4+Shift+? nop"
     * outright with "Unknown key or button", which invalidates the whole config
     * file, and it silently canonicalises "Space" to "space" so a literal
     * comparison against the binding event would never match.
     */
    public string to_keysym (string key) {
        switch (key) {
            case "Enter":     return "Return";
            case "↑":       return "Up";
            case "↓":       return "Down";
            case "←":       return "Left";
            case "→":       return "Right";
            case "Space":
            case "space":     return "space";
            case "?":         return "question";
            case "!":         return "exclam";
            case "+":         return "plus";
            case "-":         return "minus";
            case "=":         return "equal";
            case ".":         return "period";
            case ",":         return "comma";
            case "/":         return "slash";
            case "\\":        return "backslash";
            case ";":         return "semicolon";
            case "'":         return "apostrophe";
            case "`":         return "grave";
            case "[":         return "bracketleft";
            case "]":         return "bracketright";
            case "Backspace": return "BackSpace";
            case "Prtscr":
            case "PrtScr":    return "Print";
            default:          return key;
        }
    }
  }
}
