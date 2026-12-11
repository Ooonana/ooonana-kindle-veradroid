#!/usr/bin/env python3
"""Package an already-built, pinned VeraDroid base with ordinary companion apps."""
import argparse
import copy
import hashlib
import io
import re
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path
import zipfile

STAGE = Path(__file__).resolve().parent
BASE_SHA = '84199fb787c95f30c16f97949c2465202129ec5e8a35a62c3c8f105d59ad6376'
BUNDLE = 'veradroid-legacy-0.9.88.tar.gz'
PREFIX = 'veradroid-pw6/'
ROOTFS = PREFIX+'rootfs.tar.gz'
INDEX = PREFIX+'SHA256SUMS'
HOME_OVERLAY = PREFIX+'apks/VeraHome.apk'
HOME_RUNTIME = './system/priv-app/VeraHome/VeraHome.apk'
APPS = {'OoonanaKeyboard': 'org.ooonana.inputmethod.english',
        'OoonanaReaderHub': 'org.ooonana.readerhub'}

def check(condition, error):
    if not condition:
        raise ValueError(error)

def filestream_sha(fp):
    with fp:
        return hashlib.file_digest(fp, 'sha256').hexdigest()

def sha_file(path):
    return filestream_sha(path.open('rb'))

def write_file(inputfile, output):
    with inputfile, output.open('wb') as out:
        shutil.copyfileobj(inputfile, out)

def apk_verify(bt, path):
    cmds = [str(bt/'apksigner'), 'verify', '--min-sdk-version','25','--max-sdk-version','25','--print-certs', str(path)]
    s = subprocess.check_output(cmds, text=True)
    with zipfile.ZipFile(path) as z:
        check(z.testzip() is None, f'APK CRC failure: {path.name}')
    c = re.search(r'^Signer #1 certificate SHA-256 digest: ([0-9a-f]+)$', s, re.MULTILINE)
    check(c is not None and s.count(' certificate SHA-256 digest:') == 1, f'Unexpected signer: {path.name}')
    return c.group(1)

def inspect_app(bt, path, package):
    badging = subprocess.check_output([str(bt/'aapt2'), 'dump','badging',str(path)],text=True)
    check(f"package: name='{package}'" in badging and "sdkVersion:'25'" in badging, f'Wrong package or min SDK: {path.name}')
    check("uses-permission" not in badging and 'application-debuggable' not in badging, f'Unexpected permission/debug APK: {path.name}')
    source = subprocess.check_output([str(bt/'aapt2'), 'dump','xmltree','--file','AndroidManifest.xml',str(path)],text=True)
    check('sharedUserId' not in source and 'E: provider' not in source and 'E: receiver' not in source,
          f'Unexpected shared UID or component: {path.name}')
    check(package!='org.ooonana.inputmethod.english' or 'android.permission.BIND_INPUT_METHOD' in source,
          'Keyboard service must still require Android input-method binding')
    return apk_verify(bt,path)

def tar_rebuild(original, output, replace, additions=None):
    replacements = set(replace)
    with tarfile.open(original,'r|gz') as r, tarfile.open(str(output),'w|gz',compresslevel=3) as w:
        for m in r:
            if m.name not in replacements:
                w.addfile(m,r.extractfile(m) if m.isfile() else None)
                continue
            replacements.remove(m.name)
            n = copy.copy(m)
            n.pax_headers = {k:v for k,v in m.pax_headers.items() if k!='size'}
            f = replace[m.name]
            check(m.isfile(), f'Cannot replace non-file: {m.name}')
            n.size = f.stat().st_size
            with f.open('rb') as data:
                w.addfile(n,data)
        check(not replacements, f'Missing replace entries: {replacements}')
        for name, path in (additions or {}).items():
            info=tarfile.TarInfo(name)
            info.uid=info.gid=0
            if path is None:
                info.type=tarfile.DIRTYPE
                info.mode=0o755
                w.addfile(info)
            else:
                info.size=path.stat().st_size
                info.mode=0o644
                with path.open('rb') as fp:
                    w.addfile(info,fp)

def manifest(path):
    entries={}
    with tarfile.open(path,'r|gz') as t:
        for m in t:
            check(m.name not in entries,f'Duplicate tar member: {m.name}')
            entries[m.name] = (m.type,m.uid,m.gid,m.mode,m.linkname,
                filestream_sha(t.extractfile(m)) if m.isfile() else None)
    return entries

def diff_verified(original,output,replace,additions=None):
    a,b=manifest(original),manifest(output)
    check(set(a) <= set(b),'Member removed')
    check(set(b)-set(a) == set(additions or {}),'Unexpected TAR additions')
    check(all(a[k][:-1] == b[k][:-1] for k in a),'Existing TAR metadata changed')
    check({k for k in a if a[k]!=b[k]} == set(replace),'Unexpected TAR payload changes')
    for k,v in (additions or {}).items():
        expected=(tarfile.DIRTYPE,0,0,0o755,'',None) if v is None else (tarfile.REGTYPE,0,0,0o644,'',sha_file(v))
        check(b[k]==expected, f'Unexpected add entry metadata: {k}')
    return b

def build(base, output, apps_dir, bt, home=None, summary=None):
    check(sha_file(base)==BASE_SHA,'Not the pinned Preview 1 ZIP')
    check(not output.exists(),'Output exists; choose a new path')
    with tempfile.TemporaryDirectory(prefix='ooonana-pw4-',dir=output.parent) as temp:
        p=Path(temp); orig_bundle=p/'bundle-old'; new_bundle=p/'bundle-new'
        with zipfile.ZipFile(base) as z:
            check(z.testzip() is None,'Input ZIP CRC failure')
            write_file(z.open(BUNDLE),orig_bundle)
            check(z.read(BUNDLE+'.sha256').decode().split()[0]==sha_file(orig_bundle),'Input ZIP checksum mismatch')
        with tarfile.open(orig_bundle) as r:
            orig_root=p/'rootfs-old'; write_file(r.extractfile(ROOTFS),orig_root)
            old_apk=p/'OriginalVeraHome.apk'; write_file(r.extractfile(HOME_OVERLAY),old_apk)
            lines=r.extractfile(INDEX).read().decode().splitlines()
        trusted=apk_verify(bt,old_apk)
        with tarfile.open(orig_root) as r:
            check(filestream_sha(r.extractfile(HOME_RUNTIME))==sha_file(old_apk),'Original VeraHome copies differ')
        new_root=p/'rootfs-new'; adds={}; certs={}
        for name,package in APPS.items():
            path=apps_dir/(name+'.apk')
            certs[package]=inspect_app(bt,path,package)
            adds['./system/app/'+name]=None
            adds['./system/app/'+name+'/'+name+'.apk']=path
        check(len({trusted,*certs.values()})==3,'Companions must have independent signers')
        repl={}
        outer={}
        if home is not None and sha_file(home)!=sha_file(old_apk):
            check(apk_verify(bt, home)==trusted,'Replacement VeraHome signer differs from baseline')
            with zipfile.ZipFile(home) as a, zipfile.ZipFile(old_apk) as b:
                clean=lambda z: {x for x in z.namelist() if not x.startswith('META-INF/') and not re.fullmatch(r'classes[0-9]*\.dex',x)}
                check(clean(a)==clean(b) and all(a.read(x)==b.read(x) for x in clean(b)),
                    'VeraHome non-DEX archive entries changed')
            repl[HOME_RUNTIME]=home
            outer[HOME_OVERLAY]=home
        tar_rebuild(orig_root,new_root,repl,adds)
        diff_verified(orig_root,new_root,repl,adds)
        outer[ROOTFS]=new_root
        checks={}
        for l in lines:
            h,n=l.split('  ',1)
            check(re.fullmatch('[0-9a-f]{64}',h) is not None and n not in checks, 'Unexpected SHA256SUMS format')
            checks[n]=h
        check(set(replace.removeprefix(PREFIX) for replace in outer) <= set(checks),'Replacement missing from SHA256SUMS')
        idx=p/'checksum'
        idx.write_text(''.join(f'{sha_file(outer[PREFIX+n]) if PREFIX+n in outer else h}  {n}\n' for n,h in checks.items()))
        outer[INDEX]=idx
        tar_rebuild(orig_bundle,new_bundle,outer)
        updated=diff_verified(orig_bundle,new_bundle,outer)
        for line in idx.read_text().splitlines():
            expected,n=line.split('  ',1)
            check(updated[PREFIX+n][-1]==expected,f'Internal digest failed: {n}')
        bundle_sha=sha_file(new_bundle)
        tmpzip=p/'output.zip'
        with zipfile.ZipFile(base) as a,zipfile.ZipFile(tmpzip,'w') as b:
            for m in a.infolist():
                if m.filename==BUNDLE:
                    with b.open(copy.copy(m),'w') as w,new_bundle.open('rb') as r:
                        shutil.copyfileobj(r,w)
                elif m.filename==BUNDLE+'.sha256':
                    b.writestr(copy.copy(m),f'{bundle_sha}  {BUNDLE}\n')
                elif m.filename=='README.txt':
                    read=a.read(m)+b'\nThis test image adds independently signed Ooonana English Keyboard and Ooonana Reader Hub as ordinary Android system apps. Select the new keyboard explicitly in Android Settings; VeraIME stays available and is not switched. Reader Hub Open once uses the VeraHome picker and needs an installed reader. Android runtime and Paperwhite 4 hardware are unverified for this image.\n'
                    if summary:read+=b'\n'+summary.encode()+b'\n'
                    licenses=[STAGE.parent/name/'LICENSE' for name in ('keyboard','reader-hub')]
                    check(all(p.read_bytes()==licenses[0].read_bytes() for p in licenses),'Companion licenses differ')
                    read+=b'\nCompanion app licenses: Ooonana English Keyboard and Ooonana Reader Hub, Copyright 2026 Ooonana contributors, Apache License 2.0. Source and attribution are provided in the Ooonana VeraDroid fork.\n'+licenses[0].read_bytes()
                    b.writestr(copy.copy(m),read)
                else:
                    b.writestr(copy.copy(m),a.read(m))
        with zipfile.ZipFile(base) as a,zipfile.ZipFile(tmpzip) as b:
            check(b.testzip() is None and a.namelist()==b.namelist(),'Output ZIP format mismatch')
            check(all(a.read(n)==b.read(n) for n in a.namelist() if n not in (BUNDLE,BUNDLE+'.sha256','README.txt')),
                'Installer/bootstrap changed')
            check(filestream_sha(b.open(BUNDLE))==bundle_sha, 'Output ZIP content mismatch')
        tmpzip.replace(output)
        digest=sha_file(output)
        Path(str(output)+'.sha256').write_text(digest+'  '+output.name+'\n')
        print(f'Verified {len(checks)} original checksum entries, 2 separate APK signatures, and unchanged bootstrap, installer, Android defaults, and all native binaries.')
        print(digest,output.name)

def cli():
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument('--base',type=Path,required=True)
    a.add_argument('--output',type=Path,required=True)
    a.add_argument('--apps',type=Path,required=True)
    a.add_argument('--build-tools',type=Path,required=True)
    a.add_argument('--verahome',type=Path)
    a.add_argument('--summary')
    ns=a.parse_args()
    ns.output.resolve().parent.mkdir(parents=True,exist_ok=True)
    build(ns.base.resolve(),ns.output.resolve(),ns.apps.resolve(),ns.build_tools.resolve(),ns.verahome.resolve() if ns.verahome else None,ns.summary)
if __name__=='__main__':
    cli()
