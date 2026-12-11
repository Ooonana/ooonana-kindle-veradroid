#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Apply the PW4 Settings and app-grid corrections to the exact Preview 3 DEX."""
from pathlib import Path
import json, re, shutil, sys, zipfile
STR=re.compile(r'(?m)^(\s*const-string(?:/jumbo)? [pv]\d+, )("(?:[^"\\]|\\.)*")$')
EXACT={
 'WifiActivity':{
  'Near.':'Nearby','Near Network':'Nearby networks','Wi-Fi  Network':'Wi-Fi networks','Network / Wi-Fi':'Wi-Fi',
  'No stored network read':'No saved networks found','Point upper right corner \'near, select a network input password':'Tap Nearby to scan for a network.',
  'Searching for a nearby network...':'Scanning for networks…','There\'s no Internet in the vicinity.':'No nearby networks found.',
  'Open Network (Unencrypted)':'Open network','Connection':'Connect','Connected:':'Connected: ',
  'This network needs a password.':'Enter the network password.',
  'Kindle  There\'s no such thing as a stored network.':'This network is not saved on the Kindle.',
  'Enter the password for the network. Kindle It will be stored as a stored network (the password is not available).':'Enter the Wi-Fi password. Your Kindle will save the network.',
  'The password is wrong. The router has rejected the connection. Please re-enter.':'Incorrect password. Try again.',
  'We don\'t find this network around here. Try it when you get close to the router.':'Network not found. Move closer to the router and try again.',
  '40 Not connected in seconds: the password may be wrong or the signal is too weak.':'Connection timed out. Check the password or move closer to the router.',
  '. It\'s still connected to the original network. ':' Still connected to the previous network. ',
  '.  Back to the original network. ':' Returned to the previous network. ',
  '\u2026 ( Most 40  sec)':'… (up to 40 seconds)',
 },
 'BluetoothActivity':{
  'Bluetooth / page turner':'Bluetooth page turner','Devices nearby':'Nearby devices','Matched':'Paired',
  'Matched:':'Paired: ','Matched and connected:':'Paired and connected: ','Matching failed:':'Pairing failed: ',
  'There is no matching equipment.':'No paired devices.','Click Match':'Tap to pair','Cancel Matching':'Unpair',
  'Click Match':'Tap to pair','Not yet. Just a little match.':'Not paired yet. Pair the device first.',
  'Bluetooth: Opened':'Bluetooth on','Bluetooth: Closed':'Bluetooth off','Open Bluetooth.':'Turn on',
  'This one. Kindle No Bluetooth.':'Bluetooth is unavailable on this Kindle.',
  'This one. Kindle No bluetooth.':'Bluetooth is unavailable on this Kindle.',
  'Stop Scan':'Stop scan','Stopping scanning...':'Stopping scan…','I\'m looking for...':'Scanning…',
  "Cannot initialise Evolution's mail component.":'Wait for the current Bluetooth operation to finish.',
  'Point Device: Matching /  Connect; point connected equipment: disconnected; long paired equipment: cancelled pair.':'Tap to pair, connect or disconnect. Hold a paired device to unpair.',
  'Let the flipper enter a pairing mode (mostly by pressing key or pair for a few seconds, indicating a flash of light) with a "scanning" at the top right corner.':'Put the page turner in pairing mode, then tap Scan.',
  'Bluetooth didn\'t open: first click on "Open Bluetooth" above.':'Turn on Bluetooth before scanning.',
  'Key forwarding: not started (started automatically after pairing or connecting to a page-turner)':'Key forwarding starts when a page turner connects.',
  'Scanning nearby equipment... (can be stopped and connected directly below point)':'Scanning… Tap a device to stop scanning and connect.',
  ' A device. When you don\'t see the flipper, let it go back into pairing mode and sweep again.':' device(s). If yours is missing, put it back in pairing mode and scan again.',
 },
 'BlocksSettings':{
  'Network and Bluetooth':'Wi-Fi & Bluetooth','Wi-Fi  Network':'Wi-Fi networks',
  'Toggle saved networks, or connect to a new network nearby':'Switch saved networks or join a nearby one.',
  'Scan, pair, link to Bluetooth Page Turner':'Find, pair and connect a Bluetooth page turner.',
  'Network & Debug Progress':'Advanced network & diagnostics','Mobile Phone Management Web Page':'Enable wireless transfer',
  'Same. Wi-Fi  Use your cell phone./ Computer Browser Uploads, Installs, Manages Files and Settings':'Use a phone or computer on the same Wi-Fi to transfer books and manage files.',
  "When it's turned on, the phone and... Kindle  With one. Wi-Fi,  Enter the address and address shown here in the browser PIN.":'Turn this on, then open the shown address and enter the PIN from a device on the same Wi-Fi.',
  'Wallpaper, Icons and Status Bar':'App grid, wallpaper & icons',
  'Custom Wallpaper. Icon Package. Top status bar switch':'Change apps per row, wallpaper, icons or the status bar.',
  'Lock Wallpaper / Screensaver':'Lock screen & screensaver',
  'Customized hibernation lock wallpapers and screenpaint pictures':'Choose what your Kindle shows when it sleeps.',
  'Wallpaper pictures displayed when setting the hibernation lock screen':'Choose a wallpaper for the sleeping Kindle.',
  'Screen Orientation':'Screen orientation','Rotate Screen':'Rotate screen',
  'Power and Return':'Power & return to Kindle',
  'Clear the backstage.':'Clear background apps','Clear the whole image while cutting the software':'Full refresh when switching apps',
  'First screen flash once while switching backstage software':'Clear ghosting once when switching apps.',
 },
 'BlocksHome':{
  'Close. Show the full menu with all settings':'Off · Show all menus and settings',
  '· Folding of compact cards, hidden redundancy buttons, progression settings':'On · Compact cards and collapsed advanced settings',
 },
 'BlocksPanel':{
  'Auto Brightness':'Auto brightness','Refresh Mode. Global Default':'Refresh mode · global default',
  'Rotate Screen':'Rotate screen','Clear the backstage. Speed. Power.':'Clear background apps',
  'Clear the backstage, speed up, power up.':'Close unused background apps.',
 },
 'HomeActivity':{
  'Number of applications per line':'Apps per row','The more rows the smaller the icons.':'Choose 2 to 5 apps per row. More columns make each tile narrower.',
  '2  individual':'2','3  individual':'3','4  individual':'4','5  individual':'5',
  'Apply Sorting':'App sort order','Wi-Fi  Network':'Wi-Fi networks',
  'Scan, pair, connect to the bluetooth flipper, select the key to turn the page.':'Pair a Bluetooth page turner and choose its keys.',
  'Networking, stored networks, Bluetooth equipment, DNS':'Wi-Fi, saved networks, Bluetooth and DNS',
  'Slide edges, double-finger gestures, quadrant length, navigational keys':'Edge swipes, two-finger gestures, corner shortcuts and navigation',
  'Enable gestures':'Enable touch gestures',
  'Pull back from the bottom of the screen and open the panel at the top. High: a little bit closer to the edge, even a little slide; low: must be sidelined, slide longer and not easily mistook.':'Swipe down from the top edge to open Quick Controls. Higher sensitivity needs a shorter swipe.',
  'Desktop Wallpaper':'Home wallpaper',
 },
}
PREFIX={
 'WifiActivity':{"Here it is. Kindle A network":'Tap a saved network to switch. Tap Nearby networks to scan and join a new one.',
 '40 No connection in seconds:':'Connection timed out. Check the signal or reconnect in Kindle Settings.'},
 'HomeActivity':{'List in Kindle  Saved on Wi-Fi,':'Switch saved networks or join a nearby one. You can also hold the Wi-Fi tile in Quick Controls.'},
}
def once(s,a,b):
    assert s.count(a)==1,a
    return s.replace(a,b,1)

def method(s,sig,fn):
    pat=rf'(?ms)^\.method {re.escape(sig)}\n.*?^\.end method$'
    s,n=re.subn(pat,lambda m:fn(m[0]),s)
    assert n==1,sig
    return s

def copy_edit(f):
    edits=EXACT.get(f.stem,{})
    prefixes=PREFIX.get(f.stem,{})
    seen=set()
    changes=[]
    def change(m):
        try: old=json.loads(m[2].replace("\\'", "'"))
        except ValueError:return m[0]
        k=old if old in edits else next((a for a in prefixes if old.startswith(a)),None)
        if k is None:return m[0]
        seen.add(k)
        new=(edits|prefixes)[k]
        changes.append((f.stem,old,new))
        return m[1]+json.dumps(new,ensure_ascii=True)
    before=f.read_text();after=STR.sub(change,before)
    assert not ((edits.keys()|prefixes.keys())-seen),(f.stem,(edits.keys()|prefixes.keys())-seen)
    assert STR.sub(r'\1"<text>"',before)==STR.sub(r'\1"<text>"',after)
    f.write_text(after)
    return changes

def patch(root,helpers,report):
    d=root/'com/veradroid/home'
    all_edits=[t for c in sorted(EXACT.keys()|PREFIX.keys()) for t in copy_edit(d/(c+'.smali'))]
    f=d/'BlocksHome.smali'
    s=f.read_text()
    s=method(s,'private appCols()I',lambda v:once(v, '''    .registers 2

    iget-object v0, p0, Lcom/veradroid/home/BlocksHome;->a:Lcom/veradroid/home/HomeActivity;

    invoke-static {v0}, Lcom/veradroid/home/OoonanaGrid;->columns(Landroid/content/Context;)I''','''    .registers 3

    iget-object v0, p0, Lcom/veradroid/home/BlocksHome;->a:Lcom/veradroid/home/HomeActivity;
    iget-object v1, p0, Lcom/veradroid/home/BlocksHome;->prefs:Landroid/content/SharedPreferences;
    invoke-static {v0, v1}, Lcom/veradroid/home/OoonanaGrid;->columns(Landroid/content/Context;Landroid/content/SharedPreferences;)I'''))
    s=method(s,'private appTile(Landroid/content/pm/ResolveInfo;)Landroid/view/View;',lambda v:once(v,
      '    invoke-static {v0}, Lcom/veradroid/home/OoonanaGrid;->style(Landroid/widget/LinearLayout;)V',
      '    invoke-static {v0, v2}, Lcom/veradroid/home/OoonanaGrid;->style(Landroid/widget/LinearLayout;Landroid/widget/TextView;)V'))
    def signature(v):
        return once(v,'    const-string/jumbo v2, "cols"\n\n    const/4 v3, 0x3',
                      '    const-string/jumbo v2, "cols"\n\n    const/4 v3, 0x0')
    s=method(s,'private appsSig(Ljava/lang/String;J)Ljava/lang/String;',signature)
    f.write_text(s)
    f=d/'HomeActivity.smali'; s=f.read_text()
    start=s.index('    .line 2491\n    const-string/jumbo v4, "Apps per row"')
    end=s.index('    .line 2492\n',start)
    fragment=s[start:end]
    assert '->localChoice(' in fragment
    fragment=once(fragment,'    const/4 v9, 0x3\n', '''    const/4 v9, 0x3

    move-object/from16 v2, p0
    invoke-static {v2}, Lcom/veradroid/home/Blocks;->on(Landroid/content/Context;)Z
    move-result v2
    if-eqz v2, :ooonana_columns_default_ready
    move-object/from16 v2, p0
    invoke-static {v2}, Lcom/veradroid/home/OoonanaGrid;->defaultColumns(Landroid/content/Context;)I
    move-result v9
    :ooonana_columns_default_ready
''')
    f.write_text(s[:start]+fragment+s[end:])
    sources=sorted((helpers/'com/veradroid/home').glob('OoonanaGrid*.smali'))
    new={x.name for x in sources}
    original={x.name for x in d.glob('OoonanaGrid*.smali')}
    assert new==original|{'OoonanaGridPolicy.smali'},(original,new)
    for x in sources:shutil.copyfile(x,d/x.name)
    report.write_text(json.dumps(all_edits,ensure_ascii=False,indent=2)+'\n')
    print(len(all_edits),'UI text replacements; grid reads preference, refreshes pages, and styles explicit label')

def pack(original,dex,out):
    with zipfile.ZipFile(original) as a,zipfile.ZipFile(out,'w') as b:
        for m in a.infolist():
            if not m.filename.startswith('META-INF/'):
                b.writestr(m,dex.read_bytes() if m.filename=='classes.dex' else a.read(m))

if __name__=='__main__':
    op=sys.argv[1]
    (patch if op=='smali' else pack)(*(Path(x) for x in sys.argv[2:]))
