# Generates the static lesson presentation as flat ODF (.fodp); soffice converts it to .odp.
import sys
from xml.sax.saxutils import escape as e

W, H = 28.0, 15.75
pages = []
styles = []

def gstyle(name, fill, stroke="none", radius=None):
    extra = ''
    styles.append(f'<style:style style:name="{name}" style:family="graphic"><style:graphic-properties draw:fill="solid" draw:fill-color="{fill}" draw:stroke="{stroke}" draw:textarea-horizontal-align="center" draw:textarea-vertical-align="middle" draw:auto-grow-height="false"{extra}/></style:style>')

def frame(cls, x, y, w, h, paras, pstyle, name=None):
    c = f' presentation:class="{cls}"' if cls else ''
    n = f' draw:name="{e(name)}"' if name else ''
    body = ''.join(f'<text:p text:style-name="{pstyle}">{e(p)}</text:p>' for p in paras)
    return (f'<draw:frame draw:style-name="grText"{c}{n} draw:layer="layout" svg:x="{x}cm" svg:y="{y}cm" svg:width="{w}cm" svg:height="{h}cm">'
            f'<draw:text-box>{body}</draw:text-box></draw:frame>')

def title(t):
    return frame('title', 1.5, 0.6, 25, 2.2, [t], 'PT', name='Tytuł slajdu')

def body(lines, y=3.4, h=10.5, x=1.5, w=25):
    return frame('outline', x, y, w, h, lines, 'PB')

def ellipse(style, cx, cy, d, text=None, pstyle='PL', name=None):
    n = f' draw:name="{e(name)}"' if name else ''
    t = f'<text:p text:style-name="{pstyle}">{e(text)}</text:p>' if text else ''
    return f'<draw:ellipse draw:style-name="{style}"{n} draw:layer="layout" svg:x="{cx - d/2:.2f}cm" svg:y="{cy - d/2:.2f}cm" svg:width="{d:.2f}cm" svg:height="{d:.2f}cm">{t}</draw:ellipse>'

def rect(style, x, y, w, h, text, pstyle, name):
    return (f'<draw:custom-shape draw:style-name="{style}" draw:name="{e(name)}" draw:layer="layout" svg:x="{x}cm" svg:y="{y}cm" svg:width="{w}cm" svg:height="{h}cm">'
            f'<text:p text:style-name="{pstyle}">{e(text)}</text:p>'
            f'<draw:enhanced-geometry svg:viewBox="0 0 21600 21600" draw:type="round-rectangle" draw:enhanced-path="M 0 0 L 21600 0 21600 21600 0 21600 Z N"/></draw:custom-shape>')

def page(name, content):
    pages.append(f'<draw:page draw:name="{e(name)}" draw:style-name="dp1" draw:master-page-name="Kosmos" presentation:presentation-page-layout-name="AL1">{content}</draw:page>')

gstyle('gSun', '#ffb300'); gstyle('gBtn', '#1e88e5'); gstyle('gBtnBack', '#6d4c41')
planets = [  # name, colour, diameter cm, centre x cm
    ('Merkury', '#9e9e9e', 0.55, 5.2), ('Wenus', '#e6b980', 0.95, 7.0), ('Ziemia', '#2e86de', 1.0, 9.0),
    ('Mars', '#d35400', 0.75, 10.9), ('Jowisz', '#d9a066', 2.6, 13.9), ('Saturn', '#e8d29b', 2.2, 17.6),
    ('Uran', '#7fd3e6', 1.55, 21.0), ('Neptun', '#3f6ad8', 1.5, 24.2)]
for n, c, d, x in planets:
    gstyle('g' + n, c)

page('Tytuł', title('Układ Słoneczny') + frame('subTitle', 1.5, 9.5, 25, 2, ['Autor: (wpisz swoje imię)'], 'PS')
     + ellipse('gSun', 23.5, 5.5, 4.0))
page('Słońce', title('Słońce') + body(['Słońce to gwiazda w środku Układu Słonecznego.',
     'Jest tak duże, że zmieściłoby ponad milion planet takich jak Ziemia.',
     'Światło ze Słońca leci do Ziemi około 8 minut.'], w=17) + ellipse('gSun', 23.0, 8.5, 6.5))
order = ['Jowisz', 'Ziemia', 'Neptun', 'Merkury', 'Saturn', 'Wenus', 'Uran', 'Mars']   # shuffled on purpose
by = {p[0]: p for p in planets}
groups = ''
labels = ''
for n in order:
    _, c, d, x = by[n]
    # Each planet is one circle (no group): in a group LibreOffice animated only the label.
    groups += ellipse('g' + n, x, 8.3, max(d, 0.8), name=n)
    labels += frame(None, x - 1.6, 10.0, 3.2, 0.9, [n], 'PL', name='Podpis ' + n)
page('Planety', title('Planety') + ellipse('gSun', -1.2, 8.3, 7.0) + groups + labels)
page('Ziemia', title('Ziemia') + body(['Ziemia to trzecia planeta od Słońca.',
     'To jedyna znana planeta, na której jest życie.',
     'Ziemia okrąża Słońce w 365 dni, a wokół własnej osi obraca się w 24 godziny.'], w=17)
     + ellipse('gZiemia', 23.0, 8.5, 6.0))
page('Slajd do ukrycia', title('Slajd do ukrycia') + body([
     'Ten slajd ukryj: w pokazie nie może być widoczny.']))
answers = [('Mars', 2.0), ('Jowisz', 8.5), ('Ziemia', 15.0), ('Neptun', 21.5)]
page('Quiz', title('Quiz: która planeta jest największa?')
     + ''.join(rect('gBtn', x, 7.0, 4.8, 2.2, n, 'PQ', n) for n, x in answers))
page('Dobrze!', title('Dobrze!') + body(['Jowisz jest największą planetą Układu Słonecznego.',
     'Zmieściłoby się w nim ponad 1300 planet takich jak Ziemia.']))
page('Spróbuj jeszcze raz', title('Spróbuj jeszcze raz!') + body(['To nie ta planeta. Pomyśl jeszcze raz.'], h=3)
     + rect('gBtnBack', 9.5, 9.0, 9.0, 2.2, 'Wróć do pytania', 'PQ', 'Wróć do pytania'))

NS = ('xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" '
      'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
      'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" '
      'xmlns:presentation="urn:oasis:names:tc:opendocument:xmlns:presentation:1.0" xmlns:xlink="http://www.w3.org/1999/xlink" '
      'xmlns:smil="urn:oasis:names:tc:opendocument:xmlns:smil-compatible:1.0" xmlns:anim="urn:oasis:names:tc:opendocument:xmlns:animation:1.0"')
def pstyle(name, size, bold=False, align='start', color='#ffffff'):
    b = ' fo:font-weight="bold"' if bold else ''
    return (f'<style:style style:name="{name}" style:family="paragraph"><style:paragraph-properties fo:text-align="{align}" fo:margin-bottom="0.25cm"/>'
            f'<style:text-properties fo:font-size="{size}pt" fo:color="{color}" style:font-name="Liberation Sans" fo:font-family="\'Liberation Sans\'"{b}/></style:style>')
doc = f'''<?xml version="1.0" encoding="UTF-8"?>
<office:document {NS} office:version="1.3" office:mimetype="application/vnd.oasis.opendocument.presentation">
<office:styles>
<style:presentation-page-layout style:name="AL1"><presentation:placeholder presentation:object="title" svg:x="1.5cm" svg:y="0.6cm" svg:width="25cm" svg:height="2.2cm"/></style:presentation-page-layout>
</office:styles>
<office:automatic-styles>
<style:page-layout style:name="PM1"><style:page-layout-properties fo:margin-top="0cm" fo:margin-bottom="0cm" fo:margin-left="0cm" fo:margin-right="0cm" fo:page-width="{W}cm" fo:page-height="{H}cm" style:print-orientation="landscape"/></style:page-layout>
<style:style style:name="dp1" style:family="drawing-page"><style:drawing-page-properties draw:fill="solid" draw:fill-color="#0b1026" draw:background-size="full" presentation:background-visible="true" presentation:background-objects-visible="true"/></style:style>
<style:style style:name="grText" style:family="graphic"><style:graphic-properties draw:fill="none" draw:stroke="none" draw:auto-grow-height="false" draw:textarea-vertical-align="top"/></style:style>
{''.join(styles)}
{pstyle('PT', 40, True)}{pstyle('PB', 24)}{pstyle('PS', 22, color='#b0bec5')}{pstyle('PL', 14, align='center')}{pstyle('PQ', 24, True, 'center')}
</office:automatic-styles>
<office:master-styles><style:master-page style:name="Kosmos" style:page-layout-name="PM1" draw:style-name="dp1"/></office:master-styles>
<office:body><office:presentation>
{''.join(pages)}
</office:presentation></office:body></office:document>'''
open(sys.argv[1], 'w', encoding='utf-8').write(doc)
