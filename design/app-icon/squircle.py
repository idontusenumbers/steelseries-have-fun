import cairosvg, math
def squircle(cx=512, cy=512, half=412, n=4.0, steps=400):
    pts=[]
    for i in range(steps):
        t=2*math.pi*i/steps; c,s=math.cos(t),math.sin(t)
        x=half*math.copysign(abs(c)**(2/n),c); y=half*math.copysign(abs(s)**(2/n),s)
        pts.append(f'{cx+x:.1f} {cy+y:.1f}')
    return 'M'+' L'.join(pts)+' Z'
DEFS='''<defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="100" x2="0" y2="1000"><stop offset="0" stop-color="#FF8A2B"/><stop offset="1" stop-color="#E8461E"/></linearGradient>
<filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="10" stdDeviation="14" flood-opacity="0.30"/></filter>
<filter id="tile" x="-10%" y="-10%" width="120%" height="130%"><feDropShadow dx="0" dy="12" stdDeviation="12" flood-opacity="0.28"/></filter></defs>'''
# tail emerges from bottom-left edge of the standard 824 squircle into the bottom margin
TAIL='<path d="M230 860 L190 1000 L440 880 Z" fill="url(#g)"/>'
TILE=f'<g filter="url(#tile)"><path d="{squircle()}" fill="url(#g)"/>{TAIL}</g>'
FONT='font-family="Helvetica Neue, Arial, sans-serif" font-weight="800"'
def svg(b): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{DEFS}{b}</svg>'
v={}
v['A']=svg(TILE+f'<text x="512" y="580" {FONT} font-size="240" text-anchor="middle" fill="#FFFFFF" letter-spacing="-8">gg hf</text>')
v['B']=svg(TILE+'<g filter="url(#sh)"><rect x="347" y="170" width="330" height="660" rx="165" ry="185" fill="#FFFFFF"/></g>'
  +'<line x1="512" y1="172" x2="512" y2="320" stroke="#E2E4E8" stroke-width="10"/><rect x="493" y="212" width="38" height="76" rx="19" fill="#FF7A1A"/>'
  +f'<text x="512" y="530" {FONT} font-size="158" text-anchor="middle" fill="#1B1D22" letter-spacing="-6">gg</text>'
  +f'<text x="512" y="700" {FONT} font-size="158" text-anchor="middle" fill="#1B1D22" letter-spacing="-6">hf</text>')
arrow='<path d="M0 0 L0 150 L38 114 L66 178 L92 166 L64 104 L114 104 Z" fill="#1B1D22" stroke="#FFFFFF" stroke-width="12" stroke-linejoin="round"/>'
v['C']=svg(TILE+f'<text x="490" y="560" {FONT} font-size="240" text-anchor="middle" fill="#FFFFFF" letter-spacing="-8">gg hf</text>'
  +f'<g transform="translate(712 540) rotate(-8)" filter="url(#sh)">{arrow}</g>')
for k,s in v.items():
    open(f's{k}.svg','w').write(s); cairosvg.svg2png(bytestring=s.encode(), write_to=f's{k}.png', output_width=512, output_height=512)
