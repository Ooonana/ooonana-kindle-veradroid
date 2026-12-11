#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Verify and package a presentation-only launcher APK against exact Preview 6."""
from pathlib import Path
import copy, sys, shutil, subprocess, tarfile, tempfile, zipfile
for directory in ('ooonana-preinstall-stage','packaging'):
    candidate=Path(__file__).resolve().parents[1]/directory
    if (candidate/'package.py').is_file(): sys.path.insert(0,str(candidate))
from package import (sha_file,write_file,apk_verify,inspect_app,tar_rebuild,diff_verified,
                     check,filestream_sha,BUNDLE,PREFIX,ROOTFS,INDEX,APPS)
HOME_OVERLAY=PREFIX+'apks/VeraHome.apk'
HOME_RUNTIME='./system/priv-app/VeraHome/VeraHome.apk' 
def build(base,home,output,bt):
    check(sha_file(base)=='867615ab037877c1056f8989ebaf52c4b23a00ee8a690877ea839093c8b4b653','Wrong Preview 6 input')
    check(not output.exists(),'Output already exists')
    with tempfile.TemporaryDirectory(dir=output.parent) as work:
        p=Path(work)
        old,new,root,new_root,index=[p/n for n in ('old','new','root','new_root','checksum')]
        with zipfile.ZipFile(base) as z:
            check(z.testzip() is None,'Bad base ZIP')
            write_file(z.open(BUNDLE),old)
            check(sha_file(old)==z.read(BUNDLE+'.sha256').decode().split()[0],'Bad base digest')
        with tarfile.open(old) as t:
            write_file(t.extractfile(ROOTFS),root)
            write_file(t.extractfile(HOME_OVERLAY),p/'old.apk')
            lines=t.extractfile(INDEX).read().decode().splitlines()
        signer=apk_verify(bt,p/'old.apk')
        check(signer==apk_verify(bt,home),'VeraHome signer changed')
        with zipfile.ZipFile(home) as a,zipfile.ZipFile(p/'old.apk') as b:
            exact=lambda z:{k for k in z.namelist() if not k.startswith('META-INF/')}
            check(exact(a)==exact(b),'APK member list changed')
            changes={k for k in exact(a) if a.read(k)!=b.read(k)}
            check(changes=={'classes.dex'},'VeraHome change must be limited to DEX')
        check(sha_file(p/'old.apk')=='6cf2b0165df3a11e198aa5a89c616f32d90da6454d16c922d44da770ad69bf9b','VeraHome baseline mismatch')
        with tarfile.open(root) as t:
            check(filestream_sha(t.extractfile(HOME_RUNTIME))==sha_file(p/'old.apk'),'Input APK copies differ')
            certs=[signer]
            for name,pkg in APPS.items():
                file=p/(name+'.apk')
                write_file(t.extractfile('./system/app/'+name+'/'+name+'.apk'),file)
                certs.append(inspect_app(bt,file,pkg))
            check(len(set(certs))==3,'Signer identity conflict')
        tar_rebuild(root,new_root,{HOME_RUNTIME:home})
        diff_verified(root,new_root,{HOME_RUNTIME:home})
        delta={HOME_OVERLAY:home,ROOTFS:new_root}
        pairs=[line.split('  ',1) for line in lines]
        index.write_text(''.join(f'{sha_file(delta[PREFIX+n]) if PREFIX+n in delta else h}  {n}\n' for h,n in pairs))
        delta[INDEX]=index
        tar_rebuild(old,new,delta)
        entries=diff_verified(old,new,delta)
        for line in index.read_text().splitlines():
            h,n=line.split('  ',1)
            check(entries[PREFIX+n][-1]==h,'Internal checksum failed: '+n)
        tmp=p/'output.zip'
        with zipfile.ZipFile(base) as a,zipfile.ZipFile(tmp,'w') as b:
            for m in a.infolist():
                if m.filename==BUNDLE:
                    with b.open(copy.copy(m),'w') as w,new.open('rb') as r:shutil.copyfileobj(r,w)
                elif m.filename==BUNDLE+'.sha256':b.writestr(copy.copy(m),sha_file(new)+'  '+BUNDLE+'\n')
                elif m.filename=='README.txt':b.writestr(copy.copy(m),b'Ooonana Kindle PW4 Preview 7\nBased on VeraDroid Legacy 0.9.88 by xyc0677 / ajie.\nRecents Option A adds a centered task card, adjacent app peeks and page dots. Settings retains the original controls and routes. Keyboard, companion apps, native files and installer are unchanged. Bluetooth Android media output is not provided. No physical PW4 testing.\n\n'+a.read(m))
                else:b.writestr(copy.copy(m),a.read(m))
        with zipfile.ZipFile(base) as a,zipfile.ZipFile(tmp) as b:
            check(b.testzip() is None and a.namelist()==b.namelist(),'Bad output ZIP')
            check(all(a.read(n)==b.read(n) for n in a.namelist() if n not in {BUNDLE,BUNDLE+'.sha256','README.txt'}),'Installer/other ZIP items changed')
            check(b.read(BUNDLE+'.sha256').decode().split()[0]==filestream_sha(b.open(BUNDLE)),'Output SHA mismatch')
        tmp.replace(output)
        digest=sha_file(output)
        Path(str(output)+'.sha256').write_text(digest+'  '+output.name+'\n')
        print(f'{len(pairs)} internal checksums verified. Exact rootfs change: VeraHome APK only. SHA-256: {digest}')
if __name__=='__main__':
    build(*(Path(s).resolve() for s in sys.argv[1:]))

