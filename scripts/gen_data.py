#!/usr/bin/env python3
"""Regenerate core/data_table.blood from github/gemoji db/emoji.json (MIT).
Usage: curl -fsSL https://raw.githubusercontent.com/github/gemoji/master/db/emoji.json -o /tmp/gemoji.json
       python3 scripts/gen_data.py /tmp/gemoji.json
"""
import json, sys
extra_aliases = {"drop_of_blood": ["blood", "plasmoji"]}
d = json.load(open(sys.argv[1] if len(sys.argv) > 1 else "/tmp/gemoji.json"))
lines = []
for x in d:
    aliases = list(x["aliases"])
    for a in x["aliases"]:
        aliases += extra_aliases.get(a, [])
    lines.append("\t".join([
        x["emoji"], ",".join(aliases), x["description"], x["category"],
        ",".join(x.get("tags", [])), "1" if x.get("skin_tones") else "0",
    ]))
body = "\n".join(lines)
assert '"""' not in body and "\\" not in body
out = f'''namespace plasmoji_core

/// Emoji dataset generated from github/gemoji (MIT, (c) GitHub, Inc.):
/// Slack-style aliases, descriptions, categories, keyword tags, skin-tone support.
/// Regenerate with scripts/gen_data.py. One entry per line, tab-separated:
/// emoji, aliases (csv), description, category, tags (csv), skin_tones (0/1).
/// {len(lines)} entries.
pub fn data_table() -> str {{
    """
{body}
"""
}}
'''
open("core/data_table.blood", "w").write(out)
print(f"wrote core/data_table.blood with {len(lines)} entries")
