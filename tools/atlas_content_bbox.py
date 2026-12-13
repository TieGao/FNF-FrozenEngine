#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
算 V-Slice / AnimateAtlas 图集（Animation.json + spritemap1.json）的**内容包围盒**，
用来标定「内容中心 / 底边相对注册点」的偏移（站位、对齐亮暗孪生都靠它）。

用法:
    python tools/atlas_content_bbox.py <图集目录> [--labels] [--json]

    --labels  逐个帧标签输出（默认只输出主时间轴第 0 帧 + 全部标签汇总）
    --json    输出 JSON（给别的脚本消费）

⚠️ 只对「用 MX 矩阵」导出的图集可靠（官方 0.8.x 导出的角色图集都是）。
   像 `philly/erect/pico_doppleganger` 这种主时间轴帧只有一个 SI 子符号 + M3D/TRP、
   子符号里没有再带 MX 的，本脚本会算成「整张画布」的尺寸（例如 1223x425），
   **不能当视觉边界用**。这类图集要在运行时读 FlxAnimate 的
   relativeX/Y + frameWidth/Height（见 PhillyErect 的诊断日志）。
"""
import json
import io
import os
import sys

IDENT = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)


def mat_mul(p, c):
    pa, pb, pc, pd, ptx, pty = p
    ca, cb, cc, cd, ctx, cty = c
    return (pa * ca + pc * cb, pb * ca + pd * cb,
            pa * cc + pc * cd, pb * cc + pd * cd,
            pa * ctx + pc * cty + ptx, pb * ctx + pd * cty + pty)


def apply(m, x, y):
    a, b, c, d, tx, ty = m
    return (a * x + c * y + tx, b * x + d * y + ty)


def load(path):
    with io.open(path, encoding='utf-8-sig') as f:
        return json.load(f)


class Atlas(object):
    def __init__(self, root):
        self.root = root
        anim = load(os.path.join(root, 'Animation.json'))
        self.root_anim = anim
        self.anim = anim['AN']
        # ⚠️ 子符号表 SD 在**文件根**，不在 AN 里面
        self.symbols = {s['SN']: s for s in (anim.get('SD') or {}).get('S', [])}
        spritemap = None
        for name in sorted(os.listdir(root)):
            if name.startswith('spritemap') and name.endswith('.json'):
                spritemap = load(os.path.join(root, name))
                break
        if spritemap is None:
            raise SystemExit('找不到 spritemap*.json: ' + root)
        self.sprites = {}
        for entry in spritemap['ATLAS']['SPRITES']:
            q = entry['SPRITE']
            self.sprites[q['name']] = (q['x'], q['y'], q['w'], q['h'], q.get('rotated', False))

    def _frame_at(self, timeline, index):
        # 每个图层各自最多命中一帧：要**遍历所有层**，不能命中第一层就返回
        # （空层 Layer_2 常常排在前面，一 break 就什么都收集不到）
        out = []
        for layer in timeline.get('L', []):
            for frame in layer.get('FR', []):
                start = frame.get('I') or 0
                dur = frame.get('DU') or 1
                if start <= index < start + dur:
                    out.append(frame)
                    break
        return out

    def _collect(self, symbol_name, index, matrix, out, depth=0):
        if depth > 12:
            return
        timeline = (self.anim['TL'] if symbol_name == self.anim.get('SN')
                    else (self.symbols.get(symbol_name) or {}).get('TL'))
        if timeline is None:
            return
        for frame in self._frame_at(timeline, index):
            for el in frame.get('E', []) or []:
                asi = el.get('ASI')
                inst = el.get('SI')
                if asi is not None:
                    local = tuple(asi['MX']) if asi.get('MX') else IDENT
                    rect = self.sprites.get(asi.get('N'))
                    if rect:
                        out.append((rect, mat_mul(matrix, local)))
                elif inst is not None:
                    local = tuple(inst['MX']) if inst.get('MX') else IDENT
                    self._collect(inst.get('SN'), inst.get('FF') or 0,
                                  mat_mul(matrix, local), out, depth + 1)

    def bbox(self, index=0):
        """返回 (left, top, right, bottom, sprite_count)"""
        items = []
        self._collect(self.anim.get('SN'), index, IDENT, items)
        if not items:
            return None
        xs, ys = [], []
        for (x, y, w, h, rotated), matrix in items:
            ww, hh = (h, w) if rotated else (w, h)
            for px, py in ((0, 0), (ww, 0), (0, hh), (ww, hh)):
                point = apply(matrix, px, py)
                xs.append(point[0])
                ys.append(point[1])
        return (min(xs), min(ys), max(xs), max(ys), len(items))

    def first_nonempty(self, limit=120):
        """主时间轴前 limit 帧里第一个有内容的帧号（第 0 帧常常是空帧）"""
        for index in range(limit):
            if self.bbox(index) is not None:
                return index
        return None

    def labels(self):
        """主时间轴上的帧标签：(名称, 起始帧)"""
        out = []
        for layer in self.anim['TL'].get('L', []):
            for frame in layer.get('FR', []):
                if frame.get('N'):
                    out.append((frame['N'], frame.get('I') or 0))
        return out


def report(root, show_labels):
    atlas = Atlas(root)
    print('== ' + root)
    index = atlas.first_nonempty()
    box = atlas.bbox(index) if index is not None else None
    if box is None:
        print('   主时间轴前 120 帧都没有内容（可能是纯 M3D/TRP 结构，脚本算不出来）')
        return
    left, top, right, bottom, count = box
    print('   首个有内容帧 frame%d  bbox=(%.1f, %.1f)-(%.1f, %.1f)  sprites=%d'
          % (index, left, top, right, bottom, count))
    print('           content center X = %+.1f   feet(底边) Y = %+.1f   宽=%.1f 高=%.1f'
          % ((left + right) / 2, bottom, right - left, bottom - top))
    labels = atlas.labels()
    if not labels:
        return
    print('   帧标签 %d 个:' % len(labels))
    for name, start in labels:
        b = atlas.bbox(start)
        if b is None:
            print('     %-22s frame%-4d (无内容)' % (name, start))
            continue
        print('     %-22s frame%-4d center=%+8.1f  feet=%+8.1f  size=%.0fx%.0f'
              % (name, start, (b[0] + b[2]) / 2, b[3], b[2] - b[0], b[3] - b[1]))
        if not show_labels:
            break


def main(argv):
    args = [a for a in argv[1:] if not a.startswith('--')]
    if not args:
        print(__doc__)
        return 1
    show_labels = '--labels' in argv
    as_json = '--json' in argv
    if as_json:
        out = {}
        for root in args:
            atlas = Atlas(root)
            out[root] = {'frame0': atlas.bbox(0),
                         'labels': {n: atlas.bbox(i) for n, i in atlas.labels()}}
        print(json.dumps(out, ensure_ascii=False, indent=1))
        return 0
    for root in args:
        report(root, show_labels)
        print()
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
