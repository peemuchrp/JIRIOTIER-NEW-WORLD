import sys
from PIL import Image
O=sys.argv[1].rstrip('/')+'/'
BG=(206,212,224); names=['front','side','rear','q1','q2','q3','q4']
s=Image.new('RGB',(7*330,2*760),BG)
for r,t in enumerate(('body','full')):
    for i,n in enumerate(names):
        x=Image.open(O+t+'_'+n+'.png').crop((135,0,465,760)); s.paste(x,(i*330,r*760),x)
s.resize((7*330*3//4,2*760*3//4),Image.LANCZOS).save(sys.argv[2])
