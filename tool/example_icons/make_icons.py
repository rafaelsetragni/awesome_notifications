import sys, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter
FONT=sys.argv[1]; OUT=sys.argv[2]
# Awesome purple -> pink (from the 0.12 icon and logo)
TOP=(0x7B,0x0A,0xC4); BOTTOM=(0xC2,0x18,0x8E)
# A Material glyph (Flutter's Icons.* codepoint) per feature package. The push
# packages show the push cloud with a mark of their service cut out of it (our
# own drawing, not the service's logo): a codepoint, or 'one'/'b' drawn here.
CLOUD=0xe16f
GLYPHS={'core':0xe44f,'schedules':0xe556,'localizations':0xe67b,'chat':0xe153,'media':0xe415,'calls':0xe126,'live_activities':0xe0ee,'foreground_service':0xe549,
        'fcm':('cloud',0xe392),'wns':('cloud',0xe6f0),'unifiedpush':('cloud',0xe450),'onesignal':('cloud','one'),'braze':('cloud','b'),'airship':('cloud',0xe54d)}
def background(size):
    img=Image.new('RGB',(size,size))
    px=img.load()
    for y in range(size):
        for x in range(size):
            t=min(1,max(0,(x*0.35+y)/(size*1.35)))   # diagonal: purple top-left -> pink bottom-right
            px[x,y]=tuple(int(TOP[i]+(BOTTOM[i]-TOP[i])*t) for i in range(3))
    return img
def glyph_ink(size, code, scale):
    # Drawn on a larger canvas, then cropped to its drawn pixels: the font's
    # text box doesn't match the glyph's ink, which left it off center.
    font=ImageFont.truetype(FONT,int(size*scale))
    big=Image.new('L',(size*2,size*2),0)
    ImageDraw.Draw(big).text((size//2,size//2),chr(code),font=font,fill=255)
    return big.crop(big.getbbox())
def mark_ink(mark, side):
    # The mark cut out of the cloud, fitted in a side x side box.
    if isinstance(mark,int):
        ink=glyph_ink(side*2,mark,0.56)
    else:
        n=512; ink=Image.new('L',(n,n),0); d=ImageDraw.Draw(ink)
        if mark=='one':   # a ring around a "1"
            d.ellipse((24,24,n-24,n-24),outline=255,width=60)
            d.rounded_rectangle((226,140,290,372),radius=10,fill=255)
            d.polygon([(290,140),(226,140),(176,190),(226,206)],fill=255)
        elif mark=='b':   # a lowercase "b": a stem and a bowl
            d.rounded_rectangle((104,40,176,472),radius=36,fill=255)
            d.ellipse((140,200,416,472),outline=255,width=70)
        ink=ink.crop(ink.getbbox())
    k=side/max(ink.size)
    return ink.resize((max(1,round(ink.width*k)),max(1,round(ink.height*k))),Image.LANCZOS)
def glyph_layer(size, code, scale=0.56, alpha=0.86):
    if isinstance(code,tuple):
        # The push cloud with the service's mark cut out of its body (the lower
        # part of the cloud, below its bumps).
        cloud=glyph_ink(size,CLOUD,scale)
        mark=mark_ink(code[1],int(cloud.height*0.50))
        hole=Image.new('L',cloud.size,0)
        hole.paste(mark,((cloud.width-mark.width)//2,int(cloud.height*0.60)-mark.height//2))
        shape=Image.composite(Image.new('L',cloud.size,0),cloud,hole)
        ink=Image.new('RGBA',shape.size,(255,255,255,0))
        ink.putalpha(shape.point(lambda a:int(a*alpha)))
    else:
        # Drawn on a larger canvas, then centered by its drawn pixels: the font's
        # text box doesn't match the glyph's ink, which left it off center.
        font=ImageFont.truetype(FONT,int(size*scale))
        big=Image.new('RGBA',(size*2,size*2),(0,0,0,0))
        ImageDraw.Draw(big).text((size//2,size//2),chr(code),font=font,fill=(255,255,255,int(255*alpha)))
        ink=big.crop(big.getchannel('A').getbbox())
    layer=Image.new('RGBA',(size,size),(0,0,0,0))
    layer.paste(ink,((size-ink.width)//2,(size-ink.height)//2))
    return layer
def icon(name,size=1024,scale=0.56):
    bg=background(size).convert('RGBA')
    return Image.alpha_composite(bg,glyph_layer(size,GLYPHS[name],scale))
def foreground(name,size=432):   # Android adaptive foreground: glyph inside the 66% safe zone
    return glyph_layer(size,GLYPHS[name],scale=0.42)
if __name__=='__main__':
    sheet=Image.new('RGB',(len(GLYPHS)*272+16,288),(245,245,245))
    for i,n in enumerate(GLYPHS):
        ic=icon(n,256).resize((256,256))
        mask=Image.new('L',(256,256),0); ImageDraw.Draw(mask).rounded_rectangle((0,0,255,255),radius=56,fill=255)
        sheet.paste(ic,(16+i*272,16),mask)
    sheet.save(OUT+'/preview.png')
