import cairosvg, sys
sys.argv=['x']
exec(open('squircle.py').read().split("v={}")[0])
def faint_mouse(color, op, w=380, h=640, cy=520):
    cx=512; x0=cx-w/2; y0=cy-h/2
    return (f'<g opacity="{op}" transform="rotate(-45 {cx} {cy})"><rect x="{x0}" y="{y0}" width="{w}" height="{h}" rx="{w/2}" ry="{w*0.56}" fill="{color}"/>'
            f'<line x1="{cx}" y1="{y0}" x2="{cx}" y2="{y0+h*0.36}" stroke="url(#g)" stroke-width="14"/>'
            f'<rect x="{cx-24}" y="{y0+h*0.12}" width="48" height="96" rx="24" fill="url(#g)"/></g>')
TEXT=f'<text x="512" y="765" {FONT} font-size="240" text-anchor="middle" fill="#FFFFFF" letter-spacing="-8">gg hf</text>'
v={'F1':svg(TILE+faint_mouse('#C2360F',0.55)+TEXT),
   'F2':svg(TILE+faint_mouse('#B52F0C',0.85)+TEXT),
   'F3':svg(TILE+faint_mouse('#C2360F',0.6,w=460,h=760,cy=530)+TEXT)}
for k,s in v.items():
    open(f'{k}.svg','w').write(s); cairosvg.svg2png(bytestring=s.encode(), write_to=f'{k}.png', output_width=512, output_height=512)
# small-size check of F1
cairosvg.svg2png(bytestring=v['F1'].encode(), write_to='F1_32.png', output_width=32, output_height=32)
