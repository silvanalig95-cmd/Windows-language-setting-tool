"""Builds HTML replicas of the Language Profile WPF window (layout and colors from the XAML in
LanguageProfile.ps1, texts from the real engine output in lines.json). Rendered to PNG by shot.js."""
import html, json, os, sys

D = os.path.dirname(os.path.abspath(__file__))
data = json.load(open(os.path.join(D, 'lines.json'), encoding='utf-8'))
OUT = os.path.join(D, 'html')
os.makedirs(OUT, exist_ok=True)

def e(s):
    return html.escape(str(s).replace('Western Sahara', 'United States'))

BADGES = {'OK': ('OK', '#2E7D32'), 'Auto': ('AUTOMATIC', '#1565C0'), 'Blocked': ('BLOCKED', '#C62828'), 'Warn': ('WARNING', '#E65100'),
          'Risk': ('RE-ADD RISK', '#AD1457'), 'Info': ('INFO', '#607D8B'), 'Set': ('SET', '#1565C0'), 'Remove': ('REMOVE', '#B71C1C'),
          'Install': ('INSTALL', '#00838F'), 'Keep': ('UNCHANGED', '#9E9E9E')}

def report(lines):
    out = []
    for l in lines:
        lv, tx = l['Level'], l['Text']
        if lv in ('Heading1', 'Heading2'):
            out.append(f'<div class="{lv.lower()}">{e(tx)}</div>')
            continue
        b = BADGES.get(lv)
        badge = f'<div class="badgecol"><span class="badge" style="background:{b[1]}">{b[0]}</span></div>' if b else ''
        cls = 'mono' if lv == 'Text' else ''
        body = f'<div class="main {cls}">{e(tx)}</div>'
        for d in l.get('Detail') or []:
            body += f'<div class="detail">{e(d)}</div>'
        for s in l.get('Steps') or []:
            body += f'<div class="stepl">-&gt; {e(s)}</div>'
        out.append(f'<div class="line{"" if b else " nobadge"}">{badge}<div class="body">{body}</div></div>')
    return '\n'.join(out)

CSS = r"""
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; background: transparent; }
body { font-family: 'Inter', 'Segoe UI', sans-serif; font-size: 12.5px; color: #000; -webkit-font-smoothing: antialiased; }
.stage { padding: 24px; background: transparent; position: relative; }
.win { width: VAR_W; height: VAR_H; background: #fff; border: 1px solid #c4c4c4; border-radius: 8px; overflow: hidden; box-shadow: 0 8px 28px rgba(0,0,0,.28); display: flex; flex-direction: column; position: relative; }
.titlebar { height: 32px; flex: none; display: flex; align-items: center; background: #fff; font-size: 12px; color: #1a1a1a; }
.titlebar .ico { width: 16px; height: 16px; margin: 0 9px 0 12px; border-radius: 3px; background: #2b5797; color: #fff; font: bold 9px/16px 'Liberation Mono', monospace; text-align: center; }
.titlebar .t { flex: 1; }
.titlebar .cap { width: 46px; height: 32px; display: flex; align-items: center; justify-content: center; color: #333; font-size: 11px; }
.dock { flex: 1; display: flex; flex-direction: column; min-height: 0; }
.hdr { background: #1F3A5F; padding: 10px 16px; color: #fff; flex: none; }
.hdr .h1 { font-size: 19px; font-weight: 600; }
.hdr .ctx { color: #D6E4F5; font-size: 12.5px; margin-top: 1px; white-space: pre; }
.presetbar { background: #F2F5F9; border-bottom: 1px solid #D5DDE8; padding: 10px 16px; display: flex; align-items: center; flex: none; }
.presetbar .lbl { font-weight: 600; margin-right: 10px; }
.combo { height: 23px; border: 1px solid #ACACAC; background: linear-gradient(#F0F0F0, #E5E5E5); display: flex; align-items: center; padding: 0 0 0 5px; position: relative; white-space: nowrap; overflow: hidden; }
.combo::after { content: ''; position: absolute; right: 7px; top: 9px; border: 4px solid transparent; border-top: 4px solid #606060; }
.combo span { padding-right: 22px; overflow: hidden; text-overflow: clip; white-space: pre; }
.presetbar .info { flex: 1; margin: 0 12px; color: #4A5A6A; }
.btn { display: inline-flex; align-items: center; justify-content: center; border: 1px solid #707070; background: #DDDDDD; padding: 4px 12px; min-width: 80px; margin-right: 6px; white-space: nowrap; color: #000; }
.btn.dis { color: #838383; border-color: #ADB2B5; background: #F4F4F4; }
.btn.green { background: #2E7D32; color: #fff; border-color: #1B5E20; font-size: 14.5px; font-weight: 600; padding: 8px 22px; margin: 0; }
.btn.blue { background: #1565C0; color: #fff; border-color: #0D47A1; font-size: 13.5px; font-weight: 600; padding: 7px 20px; margin: 0; }
.btn.orange { background: #E65100; color: #fff; border-color: #BF360C; font-weight: 600; margin: 0; }
.stepbar { background: #fff; border-bottom: 1px solid #D5DDE8; padding: 8px 16px; display: flex; align-items: center; flex: none; }
.pill { border-radius: 11px; padding: 3px 10px; white-space: nowrap; }
.pill.done { background: #E3F1E4; color: #2E7D32; }
.pill.cur { background: #1565C0; color: #fff; font-weight: 600; }
.pill.todo { background: #EEF1F5; color: #6B7785; }
.arrow { color: #9AA5B1; margin: 0 6px; }
.hint { margin-left: 18px; color: #1F3A5F; flex: 1; }
.banner { background: #FFF4E5; border-bottom: 2px solid #E65100; padding: 8px 16px; display: flex; align-items: center; flex: none; }
.banner .txt { flex: 1; font-weight: 600; color: #8A4B00; margin-right: 12px; }
.statusbar { flex: none; background: #F0F0F0; border-top: 1px solid #D7D7D7; height: 24px; display: flex; align-items: center; padding: 0 8px; font-size: 12px; }
.statusbar .s { flex: 1; }
.tabs { flex: 1; margin: 10px; display: flex; flex-direction: column; min-height: 0; }
.tabhead { display: flex; align-items: flex-end; height: 24px; position: relative; z-index: 2; }
.tab { border: 1px solid #ACACAC; border-bottom: none; background: linear-gradient(#F0F0F0, #E5E5E5); padding: 3px 14px; margin-right: -1px; height: 22px; }
.tab.sel { background: #fff; height: 24px; padding-top: 4px; margin-bottom: -1px; position: relative; }
.tabbody { flex: 1; border: 1px solid #ACACAC; background: #fff; min-height: 0; display: flex; flex-direction: column; }
.cols { flex: 1; display: flex; padding: 6px; min-height: 0; }
.col { flex: 1; overflow: hidden; position: relative; padding-right: 14px; }
.gap { width: 14px; flex: none; }
.vscroll { position: absolute; right: 0; top: 0; bottom: 0; width: 13px; background: #F0F0F0; }
.vscroll .thumb { position: absolute; left: 2px; right: 2px; background: #CDCDCD; }
.gb { border: 1px solid #D5DFE5; border-radius: 4px; padding: 14px 8px 8px; margin: 8px 0 10px; position: relative; }
.gb > .gh { position: absolute; top: -9px; left: 7px; background: #fff; padding: 0 3px; }
.muted { color: #4A5A6A; }
.row { display: flex; align-items: center; margin-bottom: 6px; }
.row .l { width: 96px; flex: none; }
.tbox { height: 23px; border: 1px solid #ABADB3; background: #fff; flex: 1; }
.lb { border: 1px solid #ABADB3; background: #fff; height: 200px; overflow: hidden; padding: 1px; }
.lb div { padding: 1px 4px; white-space: pre; }
.lb .selitem { background: #CCE8FF; border: 1px solid #99D1FF; padding: 0 3px; }
.kbbtns { display: flex; flex-direction: column; justify-content: center; margin: 0 6px; }
.kbbtns .btn { margin: 0 0 6px 0; }
.cb { display: flex; align-items: flex-start; margin-bottom: 4px; }
.cb > div:last-child { white-space: pre-wrap; }
.cb .box { width: 13px; height: 13px; border: 1px solid #333; background: #fff; flex: none; margin: 2px 6px 0 0; position: relative; }
.cb .box.on::after { content: ''; position: absolute; left: 3px; top: 0px; width: 4px; height: 8px; border: solid #212121; border-width: 0 2px 2px 0; transform: rotate(45deg); }
.sep { border-top: 1px solid #A0A0A0; margin: 4px 0 6px; }
.note-o { margin: 0 0 6px 20px; color: #B26A00; }
.unbox { background: #FFF4E5; border: 1px solid #F0B37E; border-radius: 4px; padding: 6px 8px; margin: 2px 0 8px; }
.line { display: flex; margin: 2px 0; }
.badgecol { width: 108px; flex: none; }
.badge { display: inline-block; width: 102px; text-align: center; color: #fff; font-weight: 700; font-size: 10px; border-radius: 3px; padding: 1px 4px; margin-top: 1px; letter-spacing: .1px; }
.body { flex: 1; min-width: 0; }
.main { line-height: 1.35; }
.main.mono { font-family: 'Liberation Mono', monospace; font-size: 12px; white-space: pre-wrap; }
.detail { font-size: 11.5px; color: #55606B; line-height: 1.35; }
.stepl { font-size: 11.5px; color: #263238; margin-left: 8px; }
.heading1 { font-size: 14.5px; font-weight: 600; color: #1F3A5F; margin: 14px 0 3px; }
.heading2 { font-size: 12.5px; font-weight: 600; color: #1F3A5F; margin: 8px 0 3px; }
.footer { margin: 6px 6px 2px; background: #F2F5F9; border: 1px solid #D5DDE8; border-radius: 4px; padding: 8px 12px; display: flex; align-items: center; flex: none; }
.footer .t { flex: 1; margin-right: 14px; }
.applygrid { flex: 1; display: flex; flex-direction: column; padding: 6px; min-height: 0; }
.panel { flex: 1; overflow: hidden; position: relative; padding-right: 22px; min-height: 0; }
.prg { height: 16px; border: 1px solid #BCBCBC; background: #E6E6E6; }
.log { height: 200px; flex: none; border: 1px solid #ABADB3; font-family: 'Liberation Mono', monospace; font-size: 11.5px; white-space: pre; overflow: hidden; padding: 2px 4px; line-height: 1.45; position: relative; }
.dlg { position: absolute; background: #fff; border: 1px solid #b8b8b8; border-radius: 8px; overflow: hidden; box-shadow: 0 12px 40px rgba(0,0,0,.35); display: flex; flex-direction: column; z-index: 10; }
.mb .body2 { display: flex; padding: 22px 22px 18px; }
.mb .q { width: 32px; height: 32px; border-radius: 50%; background: #1565C0; color: #fff; font: 600 20px/32px 'Inter', sans-serif; text-align: center; flex: none; margin-right: 14px; }
.mb .q.warn { background: #F2B600; color: #000; border-radius: 3px; clip-path: polygon(50% 0, 100% 100%, 0 100%); }
.mb .msg { white-space: pre-wrap; line-height: 1.4; font-size: 12.5px; }
.mb .bar { background: #F0F0F0; padding: 12px 14px; display: flex; justify-content: flex-end; }
.mb .bar .btn { min-width: 86px; }
.console { width: 760px; background: #0C0C0C; border: 1px solid #444; border-radius: 8px; overflow: hidden; box-shadow: 0 8px 28px rgba(0,0,0,.35); }
.console .ct { height: 32px; background: #fff; display: flex; align-items: center; font-size: 12px; color: #1a1a1a; }
.console pre { margin: 0; padding: 8px 10px 60px; color: #CCCCCC; font: 13px/1.4 'Liberation Mono', monospace; white-space: pre-wrap; }
"""

def titlebar(title, icon='&gt;_', dialog=False):
    ico = f'<div class="ico">{icon}</div>' if icon else '<div style="width:14px"></div>'
    caps = '<div class="cap">&#x2715;</div>' if dialog else '<div class="cap">&#x2014;</div><div class="cap">&#x25A2;</div><div class="cap">&#x2715;</div>'
    return f'<div class="titlebar">{ico}<div class="t">{e(title)}</div>{caps}</div>'

STEP_LABELS = ['Choose settings', 'Preview changes', 'Apply', 'Sign out / restart']
CHECK = '&#x2713;'

def stepbar(step, hint):
    parts = []
    for i, lab in enumerate(STEP_LABELS, 1):
        if i < step:
            parts.append(f'<span class="pill done">{CHECK}&nbsp;&nbsp;{lab}</span>')
        elif i == step:
            parts.append(f'<span class="pill cur">{i}&nbsp;&nbsp;{lab}</span>')
        else:
            parts.append(f'<span class="pill todo">{i}&nbsp;&nbsp;{lab}</span>')
    return '<div class="stepbar" id="ann-steps">' + '<span class="arrow">&gt;</span>'.join(parts) + f'<div class="hint">{e(hint)}</div></div>'

CTX = 'Windows 11 Enterprise 25H2 (build 26200.7171)   |   Running as CONTOSO\\adm-jdoe (elevated)   |   Signed in: CONTOSO\\j.doe'
PRESET_INFO = 'English (United States) display, German (Switzerland) formats, Switzerland, Swiss German keyboard'

def chrome(step, hint, tab, body, status, banner=None, overlay='', w=1280, h=900, busy=False):
    tabs = ''.join(f'<div class="tab{" sel" if t == tab else ""}">{t}</div>' for t in ['Configure', 'Status', 'Preview and apply', 'Restore'])
    ban = ''
    if banner:
        ban = f'<div class="banner" id="ann-banner"><div class="txt">{e(banner)}</div><span class="btn orange">Restart now...</span></div>'
    prg = '<div class="prg" style="width:160px;height:12px;margin-left:8px;background:linear-gradient(90deg,#E6E6E6 0,#06B025 30%,#E6E6E6 60%)"></div>' if busy else ''
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{CSS.replace('VAR_W', str(w) + 'px').replace('VAR_H', str(h) + 'px')}</style></head>
<body><div class="stage" id="shot"><div class="win">{titlebar('Language Profile')}<div class="dock">
<div class="hdr"><div class="h1">Language Profile</div><div class="ctx">{e(CTX)}</div></div>
<div class="presetbar"><span class="lbl">Preset</span><div class="combo" style="width:280px"><span>Standard</span></div><div class="info">{e(PRESET_INFO)}</div><span class="btn green" id="ann-std">Apply standard setup</span></div>
{stepbar(step, hint)}{ban}
<div class="tabs"><div class="tabhead">{tabs}</div><div class="tabbody">{body}</div></div>
<div class="statusbar"><div class="s">{e(status)}</div>{prg}</div>
</div>{overlay}</div></div></body></html>"""

LOG_SESSION = r"""2026-11-27 09:41:05 DETAIL Window shown 1.6 s after the start.
2026-11-27 09:41:06 DETAIL Lists loaded 2.5 s after the start.
2026-11-27 09:41:06 STEP   Scanning this PC (read-only)...
2026-11-27 09:41:09 DETAIL Loaded C:\Users\m.muster\NTUSER.DAT as HKU\LanguageProfile_S-1-5-21-1-2-3-1187
2026-11-27 09:41:09 DETAIL Unloaded HKU\LanguageProfile_S-1-5-21-1-2-3-1187
2026-11-27 09:41:10 DETAIL Loaded C:\Users\Default\NTUSER.DAT as HKU\LanguageProfile_DefaultUser
2026-11-27 09:41:10 DETAIL Unloaded HKU\LanguageProfile_DefaultUser
2026-11-27 09:41:10 OK     Scan finished: 3 profile(s), 1 signed in.
2026-11-27 09:41:11 DETAIL Scan took 5.2 s (7.7 s after the start)."""

LOG_APPLY = r"""2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29 Step: Keep the regional format (check)
2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29 Step: Keyboard Layout\Preload cleanup
2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29   removed Preload entry 00000409 (0409:00000409)
2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29 Step: Language list backup (User Profile System Backup)
2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29 Step: Text input leftovers (CTF)
2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29 Step: Language settings sync off
2026-11-27 09:42:31 DETAIL   [CONTOSO\j.doe] 09:42:29 Done.
2026-11-27 09:42:34 STEP   --- Uninstall other language packs
2026-11-27 09:43:52 OK     Uninstalled de-DE
2026-11-27 09:43:52 STEP   Verifying...
2026-11-27 09:43:52 OK     Lock screen : verified
2026-11-27 09:43:53 OK     New users : verified
2026-11-27 09:43:53 OK     CONTOSO\j.doe : verified
2026-11-27 09:43:53 STEP   === Result: DoneRestart (exit code 3010)"""

def scroll(top, height):
    return f'<div class="vscroll"><div class="thumb" style="top:{top}px;height:{height}px"></div></div>'

def configure_body():
    layouts = ['French  (0000040C)', 'German  (00000407)', 'Italian  (00000410)', 'Swiss French  (0000100C)', 'Swiss German  (00000807)',
               'United Kingdom  (00000809)', 'United States-International  (00020409)', 'US  (00000409)']
    lb = ''.join(f'<div{" class=selitem" if x.startswith("Swiss German") else ""}>{e(x)}</div>' for x in layouts)
    left = f"""
<div class="gb"><span class="gh">Display language</span><div class="combo"><span>English (United States)  -  en-US     [installed]</span></div>
<div class="muted" style="margin-top:6px">Display language pack English (United States) (en-US) is installed</div></div>
<div class="gb"><span class="gh">Regional format</span>
<div class="row"><span class="l">Search</span><div class="tbox"></div></div>
<div class="row"><span class="l">Format</span><div class="combo" style="flex:1"><span>* German (Switzerland)  -  de-CH</span></div></div>
<div class="row"><span class="l"></span><span class="muted">Selected: German (Switzerland) (de-CH)  -  e.g. 27.11.2026 1&#x2019;234&#x2019;567.89</span></div>
<div class="row" style="margin:0"><span class="l">Country/region</span><div class="combo" style="flex:1"><span>Switzerland  (CH, GeoId 223)</span></div></div></div>
<div class="gb"><span class="gh">Keyboard layouts (the first one is the default)</span>
<div style="display:flex"><div style="flex:1"><div class="tbox" style="margin-bottom:4px"></div><div class="lb">{lb}</div></div>
<div class="kbbtns"><div style="height:27px"></div><span class="btn">Add &gt;</span><span class="btn">&lt; Remove</span><span class="btn">Up</span><span class="btn" style="margin:0">Down</span></div>
<div style="flex:1"><div style="font-weight:600;height:27px;display:flex;align-items:flex-end;padding-bottom:4px">Selected</div><div class="lb"><div class="selitem">1. Swiss German  (00000807)   - default</div></div></div></div>
<div class="muted" style="margin-top:6px">{e(data['KbNote'])}</div></div>"""
    cb = lambda on, txt, bold=False: f'<div class="cb"><div class="box{" on" if on else ""}"></div><div{" style=font-weight:600" if bold else ""}>{e(txt)}</div></div>'
    ready = report(data['Readiness'])
    right = f"""
<div class="gb" id="ann-applyto"><span class="gh">Apply to</span>
{cb(True, 'CONTOSO\\j.doe   -   SIGNED IN (session 1)')}
{cb(False, 'CONTOSO\\m.muster   -   not signed in')}
{cb(False, 'CONTOSO\\adm-jdoe   -   profile loaded, no desktop session - this is the elevated account running the tool')}
<div class="sep"></div>
{cb(True, 'Lock/welcome screen and system accounts')}
{cb(True, 'New user accounts (Default profile)')}
<span class="btn" style="margin-top:4px">Re-scan PC</span></div>
<div class="gb"><span class="gh">Options</span>
{cb(True, 'Disable language sync for the targets')}
{cb(True, 'Block Remote Desktop keyboard injection (IgnoreRemoteKeyboardLayout = 1)')}
{cb(False, 'Set the system locale for non-Unicode programs to de-CH')}
<div class="note-o">Needs a restart. Older (non-Unicode) programs may show garbled text if they expect another code page.</div>
<div class="unbox" id="ann-unbox">{cb(True, 'Uninstall other language packs (on by default)', True)}
<div style="margin:3px 0 0 20px;font-weight:600;color:#B71C1C">{e(data['Uninstall'])}</div>
<div style="margin:3px 0 0 20px;color:#8A4B00">Removes these translated Windows interfaces from the whole PC - for ALL users, also those not selected. The display language being applied is never removed. Needs a restart; Restore does not bring them back. Untick to keep them: Apply removes the languages from the language lists anyway.</div></div>
<div style="margin:4px 0 2px">Language pack source folder (optional, for WSUS or offline PCs):</div>
<div style="display:flex"><div class="tbox"></div><span class="btn" style="margin:0 0 0 6px">Browse...</span></div></div>
<div class="gb" id="ann-ready"><span class="gh">Readiness</span><div style="font-weight:600;color:#2E7D32;margin-bottom:6px">{e(data['Summary'])}</div>{ready}</div>"""
    footer = (f'<div class="footer"><div class="t" style="color:#2E7D32">{e(data["Summary"])} The preview shows every change; nothing is changed before you confirm.</div>'
              '<span class="btn blue" id="ann-next">Next: Preview changes&nbsp;&nbsp;&gt;</span></div>')
    return f'<div class="cols"><div class="col">{left}</div><div class="gap"></div><div class="col">{right}{scroll(0, 260)}</div></div>{footer}'

def apply_body(panel_html, apply_enabled, log, thumb=(0, 120)):
    ab = '<span class="btn blue" id="ann-apply">Apply these changes</span>' if apply_enabled else '<span class="btn blue dis" style="background:#F4F4F4;color:#A0A0A0;border-color:#ADB2B5">Apply these changes</span>'
    return f"""<div class="applygrid"><div class="panel">{panel_html}{scroll(*thumb)}</div>
<div class="footer" style="margin:8px 0"><span class="btn" id="ann-back">&lt;&nbsp;&nbsp;Back to settings</span><span class="btn dis">Cancel download</span><span class="btn">Open log</span><div style="flex:1"></div>{ab}</div>
<div style="margin-bottom:6px"><div class="prg"></div><div class="muted" style="margin-top:4px;height:14px"></div></div>
<div class="log">{e(log)}</div></div>"""

def write(name, content):
    with open(os.path.join(OUT, name + '.html'), 'w', encoding='utf-8') as f:
        f.write(content)

SESSION_STATUS = 'Scan finished 09:41:11. Log: C:\\ProgramData\\LanguageProfile\\Logs\\LanguageProfile_20261127-094104_Session_5120.log'
HINT1 = "Check the settings and who they apply to, then click 'Next: Preview changes' (bottom right). Nothing is changed before you confirm."
HINT2 = "Check the list of changes. Then click 'Apply these changes' (below the list, right). Nothing has been changed yet."
HINT4 = "Restart the PC to finish ('Restart now...' above, once the user has saved their work). (A restart also signs out CONTOSO\\j.doe.)"

# 1 Configure
write('1-configure', chrome(1, HINT1, 'Configure', configure_body(), SESSION_STATUS))

# 2 Preview: the panel scrolled to the "Preview" part
plan = data['Plan']
iu = next(i for i, l in enumerate(plan) if l['Level'] == 'Heading2' and l['Text'].startswith('CONTOSO'))
pv = report(plan[iu:])
write('2-preview', chrome(2, HINT2, 'Preview and apply', apply_body(pv, True, LOG_SESSION, (215, 215)), SESSION_STATUS))

# 3 Confirmation message box over the preview
paras = (data['Confirm'] + '\n\nContinue?').split('\n\n')
def para(t):
    pid = ''
    if t.startswith('Apply to:'): pid = ' id="ann-who"'
    elif t.startswith('UNINSTALLS'): pid = ' id="ann-un"'
    elif t.startswith('Display language:'): pid = ' id="ann-what"'
    return f'<span{pid} style="display:inline-block">{e(t)}</span>'
conf_html = '\n\n'.join(para(t) for t in paras)
mb = f"""<div class="dlg mb" style="left:330px;top:250px;width:600px">{titlebar('Apply language profile?', '', True)}
<div class="body2"><div class="q">?</div><div class="msg">{conf_html}</div></div>
<div class="bar" id="ann-yesno"><span class="btn" style="border:2px solid #0078D4">Yes</span><span class="btn" style="margin:0">No</span></div></div>"""
write('3-confirm', chrome(2, HINT2, 'Preview and apply', apply_body(pv, True, LOG_SESSION, (150, 150)), SESSION_STATUS, overlay=mb))

# 4 Restart required: result + dialog + banner
res = report(data['Result'])
why = 'Needed because the lock/welcome screen changed (Windows loads its language and keyboard at startup), language packs were removed (Windows finishes removing them during the restart).'
dlg = f"""<div class="dlg" style="left:310px;top:200px;width:640px">{titlebar('Language Profile - restart required', dialog=True)}
<div id="ann-why" style="background:#E65100;padding:12px 16px"><div style="color:#fff;font-size:19px;font-weight:600">RESTART REQUIRED</div><div style="color:#fff;margin-top:2px">{e(why)}</div></div>
<div style="padding:12px 16px">
<div style="margin-bottom:8px">The changes are saved, but they are only complete after a restart. Until then the lock screen and the language packs still show the old state.</div>
<div style="margin-bottom:12px;color:#B71C1C;font-weight:600">'Restart now' closes all open programs WITHOUT saving. Make sure the signed-in user has saved their work. 'Restart later' keeps everything open; restart the PC yourself when it suits.</div>
<div style="font-family:'Liberation Mono',monospace;font-size:11.5px;white-space:pre-wrap;color:#263238;line-height:1.4;border:1px dotted #999;padding:4px">{e(data['ResultText'])}</div></div>
<div style="background:#F2F5F9;border-top:1px solid #D5DDE8;padding:10px 14px;display:flex;justify-content:flex-end">
<span class="btn" id="ann-now" style="min-width:130px;padding:7px 18px;margin-right:10px">Restart now</span><span class="btn" id="ann-later" style="min-width:130px;padding:7px 18px;font-weight:600;border:2px solid #0078D4">Restart later</span></div></div>"""
banner = 'RESTART REQUIRED to finish (the lock/welcome screen changed (Windows loads its language and keyboard at startup), language packs were removed (Windows finishes removing them during the restart)). Until then the lock screen and the language packs still show the old state.'
write('4-restart', chrome(4, HINT4, 'Preview and apply', apply_body(res, False, LOG_APPLY), 'Apply finished.', banner=banner, overlay=dlg))

# 5 Status tab
st = report(data['Status'])
status_body = f"""<div class="applygrid"><div style="display:flex;align-items:center;margin-bottom:8px"><span class="btn" id="ann-refresh">Refresh</span><span class="muted">Read-only: the current state of every profile on this PC, hidden layouts and re-add risks.</span></div>
<div class="panel">{st}{scroll(0, 90)}</div></div>"""
write('5-status', chrome(1, HINT1, 'Status', status_body, SESSION_STATUS))

# 6 Launcher console
con = f"""<!doctype html><html><head><meta charset="utf-8"><style>{CSS.replace('VAR_W', '1px').replace('VAR_H', '1px')}</style></head><body><div class="stage" id="shot" style="display:inline-block">
<div class="console"><div class="ct"><div class="ico" style="width:16px;height:16px;margin:0 9px 0 12px;background:#1a1a1a;color:#fff;font:bold 9px/16px monospace;text-align:center;border-radius:2px">C:\\</div><div style="flex:1">C:\\WINDOWS\\system32\\cmd.exe</div><div class="cap" style="width:46px;text-align:center">&#x2014;</div><div class="cap" style="width:46px;text-align:center">&#x25A2;</div><div class="cap" style="width:46px;text-align:center">&#x2715;</div></div>
<pre>Language Profile needs administrator rights. Confirm the UAC prompt (any administrator account).
<span id="ann-wait">Starting Language Profile, the window opens in a few seconds .......</span></pre></div></div></body></html>"""
write('0-launcher', con)
print('ok', sorted(os.listdir(OUT)))
