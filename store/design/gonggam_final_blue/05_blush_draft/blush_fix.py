"""볼터치 대칭 초안: 원본 512 아이콘에서 양쪽 볼터치만 지우고,
오른쪽 볼터치 모양을 그대로 써서(왼쪽은 얼굴 축 기준 거울상) 얼굴 축에 대칭인 자리에 다시 얹는다.
다른 픽셀(안전모·눈·입·칩·배경)은 건드리지 않는다."""
import math
import sys

import numpy as np
from PIL import Image

src, out, along, perp, scale = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5])
im = Image.open(src).convert('RGBA')
a = np.asarray(im).astype(float)
rgb = a[..., :3]
R, G, B = rgb[..., 0], rgb[..., 1], rgb[..., 2]
H, W = R.shape
yy, xx = np.mgrid[0:H, 0:W]

# 얼굴 축: 두 눈 중심
E1, E2 = np.array([221.0, 313.9]), np.array([330.7, 300.4])
M = (E1 + E2) / 2
u = (E2 - E1) / np.linalg.norm(E2 - E1)
n = np.array([-u[1], u[0]])
if n[1] < 0:
    n = -n
tilt = math.degrees(math.atan2(-u[1], u[0]))  # 눈 선이 오른쪽 위로 기운 각도

pink = (R - G > 4) & (R > 200) & (B > 100)
cheekL = pink & (xx < 250) & (yy > 320) & (yy < 390) & (xx > 170)
cheekR = pink & (xx > 352) & (yy > 290) & (yy < 380)


class ndi:
    @staticmethod
    def binary_dilation(m, iterations=1):
        m = m.copy()
        for _ in range(iterations):
            m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
        return m

erase = ndi.binary_dilation(cheekL | cheekR, iterations=3) & (rgb.sum(-1) > 450)

# 지우기: 바깥 흰 카드 픽셀로 안쪽을 채움(반복 평균)
fill = rgb.copy()
known = ~erase & (rgb.sum(-1) > 720)
fill[~known & ~erase] = fill[~known & ~erase]
srcmask = known.copy()
for _ in range(200):
    acc = np.zeros_like(fill)
    cnt = np.zeros((H, W))
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        sh = np.roll(np.roll(fill * known[..., None], dy, 0), dx, 1)
        k = np.roll(np.roll(known, dy, 0), dx, 1)
        acc += sh
        cnt += k
    new = erase & ~known & (cnt > 0)
    fill[new] = acc[new] / cnt[new][:, None]
    known = known | new
    if (known | ~erase).all() and known[erase].all():
        break
fill[~erase] = rgb[~erase]

# 오른쪽 볼터치 모양(알파) 추출
white = np.array([253.0, 253.0, 253.0])
core = np.array([254.0, 136.0, 149.0])
alpha = np.clip((white[1] - G) / (white[1] - core[1]), 0, 1) * ndi.binary_dilation(cheekR, iterations=2)
ys, xs = np.nonzero(alpha > 0.02)
cR = np.array([(xs * alpha[ys, xs]).sum(), (ys * alpha[ys, xs]).sum()]) / alpha[ys, xs].sum()
pad = 40
x0, y0 = int(cR[0]) - pad, int(cR[1]) - pad
patch = Image.fromarray((alpha[y0:y0 + 2 * pad, x0:x0 + 2 * pad] * 255).astype(np.uint8))
if scale != 1:
    s = int(round(2 * pad * scale))
    patch = patch.resize((s, s), Image.LANCZOS)
    big = Image.new('L', (2 * pad, 2 * pad))
    big.paste(patch, ((2 * pad - s) // 2, (2 * pad - s) // 2))
    patch = big
mirror = patch.rotate(-tilt, Image.BICUBIC).transpose(Image.FLIP_LEFT_RIGHT).rotate(tilt, Image.BICUBIC)

newR = M + along * u + perp * n
newL = M - along * u + perp * n
res = fill.copy()
total = np.zeros((H, W))
for p, c in ((patch, newR), (mirror, newL)):
    al = np.asarray(p).astype(float) / 255
    ox, oy = int(round(c[0])) - pad, int(round(c[1])) - pad
    total[oy:oy + 2 * pad, ox:ox + 2 * pad] = np.maximum(total[oy:oy + 2 * pad, ox:ox + 2 * pad], al)
res = res * (1 - total[..., None]) + core * total[..., None]

# 겹침 검사: 눈·입(어두운 색)·칩(파랑)과 새 볼터치
dark = (rgb.sum(-1) < 300) & (yy > 260) & (yy < 400) & (xx > 180) & (xx < 380)
chip = (B > 150) & (R < 130) & (xx > 110) & (xx < 200) & (yy > 340) & (yy < 420)
hit = (total > 0.05) & ndi.binary_dilation(dark | chip, iterations=3)
print('tilt', round(tilt, 2), 'R', newR.round(1), 'L', newL.round(1), 'overlap px', int(hit.sum()))
o = np.concatenate([res, a[..., 3:]], -1).clip(0, 255).astype(np.uint8)
Image.fromarray(o, 'RGBA').save(out)
