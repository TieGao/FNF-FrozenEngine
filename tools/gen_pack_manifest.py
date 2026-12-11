#!/usr/bin/env python3
"""生成内容包的逐文件清单（path / size / sha256），供游戏内增量下载使用。

用法：
    python tools/gen_pack_manifest.py                 # 扫 content/VanillaSongs/*，写到 packfiles/
    python tools/gen_pack_manifest.py <包目录> <输出>  # 单个包

清单里的 bases 是下载根地址（按顺序回退），客户端把 path 拼在后面。
"""

import hashlib
import json
import os
import sys

REPO = 'TieGao/FNF-FrozenEngine'
BRANCH = 'main'
RAW = f'https://raw.githubusercontent.com/{REPO}/{BRANCH}/'
CDN = f'https://cdn.jsdelivr.net/gh/{REPO}@{BRANCH}/'

PACK_ROOT = os.path.join('content', 'VanillaSongs')


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def build(pack_dir, version=None):
    rel_root = pack_dir.replace(os.sep, '/').rstrip('/') + '/'
    files = []
    for root, dirs, names in os.walk(pack_dir):
        dirs[:] = sorted(d for d in dirs if not d.startswith('.'))
        for name in sorted(names):
            if name.startswith('.'):
                continue
            full = os.path.join(root, name)
            rel = os.path.relpath(full, pack_dir).replace(os.sep, '/')
            files.append({
                'path': rel,
                'size': os.path.getsize(full),
                'sha256': sha256(full),
            })

    manifest = {
        'version': version or read_version(pack_dir),
        'bases': [RAW + rel_root, CDN + rel_root],
        'files': files,
    }
    return manifest


def read_version(pack_dir):
    try:
        with open(os.path.join(pack_dir, 'pack.json'), 'r', encoding='utf-8') as f:
            return json.load(f).get('version')
    except Exception:
        return None


def main():
    if len(sys.argv) >= 3:
        pack_dir, out_path = sys.argv[1], sys.argv[2]
        manifest = build(pack_dir)
        os.makedirs(os.path.dirname(out_path) or '.', exist_ok=True)
        with open(out_path, 'w', encoding='utf-8', newline='\n') as f:
            json.dump(manifest, f, ensure_ascii=False, indent='\t')
        print(f'{out_path}: {len(manifest["files"])} files')
        return

    out_dir = 'packfiles'
    os.makedirs(out_dir, exist_ok=True)
    for name in sorted(os.listdir(PACK_ROOT)):
        pack_dir = os.path.join(PACK_ROOT, name)
        if not os.path.isdir(pack_dir):
            continue
        manifest = build(pack_dir)
        out_path = os.path.join(out_dir, f'{name}.json')
        with open(out_path, 'w', encoding='utf-8', newline='\n') as f:
            json.dump(manifest, f, ensure_ascii=False, indent='\t')
        total = sum(item['size'] for item in manifest['files'])
        print(f'{out_path}: {len(manifest["files"])} files, {total / 1048576:.1f} MB')


if __name__ == '__main__':
    main()
