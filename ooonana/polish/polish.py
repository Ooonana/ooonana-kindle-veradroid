#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Presentation-only cleanup of the Preview 2 launcher; no host/device changes."""
from pathlib import Path
import re, json, struct, sys, zipfile

EXACT={
 'BlocksHome':{'VeraDroid':'Ooonana Kindle','Quick application':'Quick apps','Device / local reader':'Device & reading','Year':' / ','Month':'','Rural calendar':'Lunar: '},
 'HomeActivity':{'VeraDroid':'Ooonana Kindle','VeraDroid ':'Ooonana Kindle · base ','Author: ajie · wenjin.jp\nAndroid ':'Based on VeraDroid by ajie · wenjin.jp\nAndroid ','VeraDroid  Reader (open directly)':'Built-in reader','Three keys.':'Five-button bar','Button + Gestures':'Bar + gestures','Row top from bottom: return':'Swipe up from bottom: Back','Automatically update':'Upstream auto-update','Update Channel':'Upstream update channel','Device & updates':'Device & upstream updates','From Mobile Phone Management VeraDroid':'Manage from your phone'},
 'HomeActivity$101':{'VeraDroid':'Ooonana Kindle','Small words on the left of the top bar of the home page, maximum 16  word; empty does not appear.':'Up to 16 characters. Leave blank to hide.'},
 'BlocksSettings':{'Device & update':'Device & upstream updates','Update Channel':'Upstream update channel','Tie the account number, export log, restore default, unmount. VeraDroid':'Account, logs, reset and uninstall','Launch at boot VeraDroid':'Launch Android at startup','Skip Amazon Library direct access after restart VeraDroid ( Three floors of anti-change brick protection)':'Start Android instead of the Kindle library after restart.','From Mobile Phone Management VeraDroid':'Manage from your phone','Electronic ink center. Open the box.':'E Ink display controls','Automatically brush all the debris.':'Auto full refresh','Auto-extract Gravity (0°↔180°)':'Auto-rotate 0° / 180°','Auto-lock the screen and save the electricity.':'Lock the screen automatically to save power.'},
 'Lib':{'Use it. VeraDroid  Reader':'Open in built-in reader'},
 'TransferActivity':{'VeraDroid  Transfer':'Wireless transfer','Fetching Wi-Fi  Address... (link first) Wi-Fi)':'Getting the address… Connect to Wi-Fi first.'},
 'UiMode':{'Welcome. VeraDroid! 10 The three core uses of the ink screen in seconds:':'Welcome to Ooonana Kindle. Start with these E Ink controls:'},
 'ReaderActivity':{'Full brush cycle':'Full refresh interval'},
 'BlocksFiles':{'Put it in. Pictures, Download  or VeraDroid/wallpaper':'Use Pictures, Download, or VeraDroid/wallpaper.'},
}
PREFIX={
 'HomeActivity':{
 'Gears: Back from bottom to top':'Gestures: swipe up for Back or down for Quick Controls. Five-button bar: Quick Controls, Recents, Home, Back and Refresh.',
 'Draws a small piece up from the bottom':'Swipe up from the bottom edge to go back. Turn this off if it conflicts with revealing the navigation bar.',
 'All the gestures below have a total switch.':'Turn the gestures below on or off together. The bottom-edge Back gesture has its own switch.',
 'A global black screen flash was immediately':'Refresh the whole screen once to clear ghosting.',
 'Auto-installation: When you return':'These are VeraDroid updates, not Ooonana updates. Installing one can overwrite this launcher. Choose Off to keep the preview.',
 'VeraDroid It\'s going to press':'Android will pause or close, depending on your Return to Kindle setting.',
 },
 'BlocksSettings':{
 '[ Comics /':'Balanced: sharp text and images with smooth page turns. Good for mixed use.',
 '[Quick-Sliding':'Fast: better for scrolling; some detail may be lost.',
 '[Ultra-fast A2':'Ultra-fast: fastest response, with less detail and more ghosting.',
 'A few pages of automatic full screen flashing':'Clear ghosting with a full refresh after the selected number of pages.',
 'A full-screen big print display':'Show the Wi-Fi address, PIN and QR code for wireless transfer.',
 },
 'UiMode':{'• HD (pure reading)':'HD for reading, Balanced for mixed use, Fast for scrolling and Ultra-fast for motion. Use Full refresh to clear ghosting.'},
}
const=re.compile(r'^(\s*const-string(?:/jumbo)? [pv]\d+, )("(?:[^"\\]|\\.)*")$',re.M)
def decode(s):return json.loads(s.replace("\\'", "'"))
def patch(path):
    changes=[]
    for name in sorted(EXACT.keys()|PREFIX.keys()):
        f=path/(name+'.smali'); before=f.read_text()
        matched=set()
        def change(m):
            try: old=decode(m[2])
            except ValueError:return m[0]
            k=old if old in EXACT.get(name,{}) else next((key for key in PREFIX.get(name,{}) if old.startswith(key)),None)
            if k is None:return m[0]
            new=(EXACT.get(name,{})|PREFIX.get(name,{}))[k]
            matched.add(k); changes.append((name,old,new))
            return m[1]+json.dumps(new,ensure_ascii=True)
        after=const.sub(change,before)
        missing=(EXACT.get(name,{}).keys()|PREFIX.get(name,{}).keys())-matched
        assert not missing,(name,missing)
        assert const.sub(r'\1"<text>"',before)==const.sub(r'\1"<text>"',after)
        f.write_text(after)
    # Translate lunar month/term display without changing calculations or time zone.
    f=path/'Lunar.smali'; before=f.read_text()
    a=before.index('    const-string/jumbo v1, "Positive"')
    b=before.index('.end method',a)
    region=before[a:b]
    terms=['Spring eq.','Qingming','Grain rain','Start summer','Grain buds','Grain in ear','Summer sol.','Minor heat','Major heat','Start autumn','End of heat','White dew','Autumn eq.','Cold dew','Frost','Start winter','Minor snow','Major snow','Winter sol.','Minor cold','Major cold','Start spring','Rain water','Insects wake']
    vals=iter([f'M{i}' for i in range(1,13)]+terms)
    def lunar(m):
        new=next(vals); changes.append(('Lunar',decode(m[2]),new)); return m[1]+json.dumps(new)
    translated,n=const.subn(lunar,region); assert n==36
    txt=before[:a]+translated+before[b:]
    txt=txt.replace('"Plum."','"Leap "').replace('"Month"','"/"')
    p=r'(?ms)^\.method static dayName\(I\)Ljava/lang/String;\n.*?^\.end method'
    txt,n=re.subn(p,'''.method static dayName(I)Ljava/lang/String;
    .registers 2
    invoke-static {p0}, Ljava/lang/Integer;->toString(I)Ljava/lang/String;
    move-result-object v0
    return-object v0
.end method''',txt)
    assert n==1 and txt.count('"Junior."')==1
    txt=txt.replace('"Junior."','"1"')
    f.write_text(txt)
    changes.append(('Lunar','localized day strings and day-one comparison','numeric days 1–30'))
    return changes

def manifest(data,old='VeraDroid',new='Ooonana Kindle'):
    assert struct.unpack_from('<HHI',data)==(3,8,len(data))
    t,h,size,count,sty,flags,start,end=struct.unpack_from('<HH6I',data,8)
    assert (t,h,sty,flags,end)==(1,28,0,0,0) and start==h+4*count
    entries=[struct.unpack_from('<I',data,8+h+i*4)[0] for i in range(count)]
    strings=data[8+start:8+size]
    b=lambda s:struct.pack('<H',len(s))+s.encode('utf-16le')+b'\0\0'
    offsets=[x for x in entries if strings[x:x+len(b(old))]==b(old)]
    assert len(offsets)==1
    x=offsets[0]; delta=len(b(new))-len(b(old))
    strings=strings[:x]+b(new)+strings[x+len(b(old)):]
    strings+=b'\0'*((-len(strings))%4)
    n=start+len(strings)
    table=struct.pack('<'+'I'*count,*(i+delta if i>x else i for i in entries))
    return struct.pack('<HHI',3,8,len(data)+n-size)+struct.pack('<HH6I',1,28,n,count,0,0,start,0)+table+strings+data[8+size:]

def web_brand(raw):
    edits={
        "<title>VeraDroid Management</title>":"<title>Ooonana Kindle</title>",
        "<b>VeraDroid Management</b>":"<b>Ooonana Kindle</b>",
        "<b>VeraDroid</b>":"<b>Ooonana Kindle</b>",
        '<div class="logo">V</div>':'<div class="logo">O</div>',
        "textContent+' · VeraDroid'":"textContent+' · Ooonana Kindle'",
        "VeraDroid Run Log</option>":"Android run log</option>",
        "['VeraDroid',h.vdversion":"['VeraDroid base',h.vdversion",
        "Automatically update VeraDroid<span":"Upstream VeraDroid updates<span",
    }
    text=raw.decode('utf-8')
    for a,b in edits.items():
        assert text.count(a)==(2 if 'class="logo"' in a else 1),a
        text=text.replace(a,b)
    return text.encode('utf-8')

if __name__=='__main__':
    mode=sys.argv[1]
    if mode=='smali':
        changes=patch(Path(sys.argv[2])/'com/veradroid/home')
        Path(sys.argv[3]).write_text(json.dumps(changes,indent=2,ensure_ascii=False)+'\n')
        print(len(changes),'presentation updates')
    elif mode=='apk':
        with zipfile.ZipFile(sys.argv[2]) as a,zipfile.ZipFile(sys.argv[4],'w') as z:
            for m in a.infolist():
                if m.filename.startswith('META-INF/'):continue
                raw=a.read(m)
                if m.filename=='AndroidManifest.xml':raw=manifest(raw)
                if m.filename=='assets/web.html':raw=web_brand(raw)
                if m.filename=='classes.dex':raw=Path(sys.argv[3]).read_bytes()
                z.writestr(m,raw)
