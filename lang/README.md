# Translations

glpictl prints English messages. A translation is a bash file named after
the language code, e.g. `de.sh`, that fills the associative array `TR`.
The key is the English message exactly as it appears in `glpictl`
(a `printf` format string), the value is the translation:

```bash
# lang/de.sh
TR['GLPI is up to date.']='GLPI ist aktuell.'
TR['Disk space: %s MB free']='Plattenplatz: %s MB frei'
TR['Upgrade to %s now?']='Jetzt auf %s aktualisieren?'
```

Keep every `%s` / `%d` in the same order. Messages without a translation
are printed in English.

Enable it in `/etc/glpictl/glpictl.conf`:

```
LANGUAGE=de
```

glpictl looks for `<code>.sh` in `LANG_DIR`, then in `lang/` next to the
script, then in `/usr/share/glpictl/lang/`. The file is sourced as root, so
it must only be writable by root.

To list all messages: `grep -oE "(_t|log|ok|warn|good|die|logq|confirm) '[^']+'" glpictl`
