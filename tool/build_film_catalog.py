"""Authored interpretations. Numeric values are artistic choices, not measurements."""
import json,re
from pathlib import Path
sources={
'Kodak':'https://www.kodakprofessional.com/photographers/resources',
'Fujifilm':'https://www.fujifilm.com/products/professional_films/',
'Ilford':'https://www.ilfordphoto.com/technical-data/',
'Kentmere':'https://www.ilfordphoto.com/technical-data/',
'Foma':'https://www.foma.cz/en/catalogue-of-products',
'CineStill':'https://cinestillfilm.com/collections/filmstock',
'Lomography':'https://shop.lomography.com/film',
'Harman':'https://harmanphoto.co.uk/',
'ADOX':'https://www.adox.de/Photo/films/',
'Rollei':'https://www.rolleianalog.com/products/',
'Bergger':'https://bergger.com/',
'Ferrania':'https://www.filmferrania.com/',
'ORWO':'https://www.orwo.shop/',
}
# brand|stock|ISO|formats|contrast|saturation|warmth|grain. Each row is
# independently authored; no random/hash-generated rendering differences.
groups={
'Colour negative':'''Kodak|Portra 160|160|135,120,220|0.86|0.88|4|12
Kodak|Portra 400|400|135,120,220|0.90|0.91|5|22
Kodak|Portra 800|800|135,120|0.96|0.96|7|34
Kodak|Ektar 100|100|135,120|1.17|1.22|1|9
Kodak|Gold 200|200|135,120|1.10|1.12|12|25
Kodak|Ultramax 400|400|135|1.13|1.15|8|35
Kodak|ColorPlus 200|200|135|1.05|1.06|11|28
Kodak|Pro Image 100|100|135|0.98|1.04|6|18
Fujifilm|Fujicolor C200|200|135|1.03|1.02|-3|27
Fujifilm|Superia X-TRA 400|400|135|1.12|1.10|-6|33
Fujifilm|Pro 160NS|160|120,220|0.85|0.90|-2|13
Fujifilm|Pro 400H|400|135,120,220|0.87|0.88|-5|21
Fujifilm|Natura 1600|1600|135|0.95|0.93|-3|46
Fujifilm|Superia Premium 400|400|135|1.08|1.13|2|30
Fujifilm|Fujicolor 100|100|135|1.00|1.06|-2|18
Fujifilm|Superia 200|200|135|1.07|1.08|-4|26
Fujifilm|Superia 800|800|135|1.09|1.04|-5|42
Fujifilm|Superia 1600|1600|135|1.12|0.99|-7|55
Fujifilm|Reala 100|100|135,120|0.94|1.02|-1|11
Fujifilm|Superia Reala 100|100|135|0.96|1.04|-2|12
Lomography|Color Negative 100|100|135,120|1.08|1.17|6|21
Lomography|Color Negative 400|400|135,120|1.12|1.19|7|34
Lomography|Color Negative 800|800|135,120|1.06|1.15|10|43
Harman|Phoenix 200|200|135,120|1.28|1.20|9|42
Harman|Phoenix II 200|200|135,120|1.17|1.12|7|33
CineStill|50D|50|135,120|0.92|1.02|3|11
CineStill|400D|400|135,120|0.96|1.04|4|26
CineStill|800T|800|135,120|1.02|0.96|-24|38
Agfa|Vista 100|100|135|1.06|1.16|5|20
Agfa|Vista 200|200|135|1.09|1.14|6|29
Agfa|Vista 400|400|135|1.12|1.10|4|39''',
'Slide':'''Fujifilm|Velvia 50|50|135,120,220|1.30|1.38|1|8
Fujifilm|Velvia 100|100|135,120,220|1.26|1.32|0|10
Fujifilm|Velvia 100F|100|135,120,220|1.22|1.24|-1|12
Fujifilm|Provia 100F|100|135,120,220|1.14|1.08|-2|9
Fujifilm|Provia 400X|400|135,120|1.12|1.10|-3|23
Fujifilm|Astia 100F|100|135,120,220|1.02|0.96|1|10
Kodak|Ektachrome E100|100|135,120|1.16|1.13|0|10
Kodak|Ektachrome E100VS|100|135,120|1.29|1.35|4|14
Kodak|Elite Chrome 100|100|135|1.18|1.16|3|15
Kodak|Kodachrome 25|25|135|1.24|1.16|8|7
Kodak|Kodachrome 64|64|135|1.23|1.19|7|12
Kodak|Kodachrome 200|200|135|1.25|1.13|6|27
Agfa|Agfachrome CT Precisa 100|100|135|1.16|1.15|2|18
Fujifilm|Sensia 100|100|135|1.10|1.06|-1|14
Fujifilm|Sensia 200|200|135|1.11|1.05|-2|22
Fujifilm|Sensia 400|400|135|1.16|1.04|-3|31
Kodak|Ektachrome 64T|64|135,120|1.15|1.09|-26|12
Kodak|Ektachrome E200|200|135,120|1.14|1.10|1|20''',
'Black and white':'''Kodak|Tri-X 400|400|135,120|1.18|0|0|39
Kodak|T-Max 100|100|135,120|1.08|0|0|10
Kodak|T-Max 400|400|135,120|1.11|0|0|22
Kodak|T-Max P3200|800|135|1.22|0|0|59
Ilford|HP5 Plus|400|135,120|1.05|0|0|35
Ilford|FP4 Plus|125|135,120|1.10|0|0|21
Ilford|Pan F Plus|50|135,120|1.24|0|0|9
Ilford|Delta 100|100|135,120|1.12|0|0|11
Ilford|Delta 400|400|135,120|1.10|0|0|24
Ilford|Delta 3200|1000|135,120|1.02|0|0|57
Ilford|XP2 Super|400|135,120|0.96|0|0|17
Ilford|SFX 200|200|135,120|1.20|0|0|28
Ilford|Ortho Plus|80|135,120|1.18|0|0|14
Ilford|Pan 100|100|135|1.08|0|0|23
Ilford|Pan 400|400|135|1.09|0|0|38
Kentmere|Pan 100|100|135,120|1.07|0|0|24
Kentmere|Pan 400|400|135,120|1.03|0|0|37
Foma|Fomapan 100 Classic|100|135,120|1.14|0|0|25
Foma|Fomapan 200 Creative|200|135,120|1.06|0|0|27
Foma|Fomapan 400 Action|400|135,120|1.17|0|0|44
Foma|Retropan 320 Soft|320|135|0.86|0|0|48
Fujifilm|Neopan Acros 100|100|135,120|1.08|0|0|8
Fujifilm|Neopan Acros II 100|100|135,120|1.12|0|0|9
Fujifilm|Neopan 400|400|135,120|1.20|0|0|31
Fujifilm|Neopan 1600|1600|135|1.29|0|0|52
Rollei|Retro 80S|80|135,120|1.24|0|0|12
Rollei|Retro 400S|400|135,120|1.28|0|0|28
Rollei|RPX 25|25|135,120|1.23|0|0|7
Rollei|RPX 100|100|135,120|1.08|0|0|20
Rollei|RPX 400|400|135,120|1.06|0|0|33
ADOX|CHS 100 II|100|135,120|1.09|0|0|19
ADOX|Silvermax 100|100|135|1.16|0|0|16
Bergger|Pancro 400|400|135,120|1.03|0|0|41
Ferrania|P30|80|135|1.34|0|0|14
Ferrania|P33|160|135|1.18|0|0|20''',
'Motion picture':'''Kodak|VISION3 50D 5203|50|135|0.88|1.02|0|8
Kodak|VISION3 200T 5213|200|135|0.89|1.00|-22|16
Kodak|VISION3 250D 5207|250|135|0.90|1.03|1|19
Kodak|VISION3 500T 5219|500|135|0.91|0.98|-24|28
Kodak|Eastman Double-X 5222|250|135|1.14|0|0|34
Kodak|Eastman Plus-X 5231|80|135|1.12|0|0|17
Kodak|VISION2 100T 5212|100|135|0.95|1.01|-20|13
Kodak|VISION2 200T 5217|200|135|0.96|1.02|-22|20
Kodak|VISION2 250D 5205|250|135|0.97|1.05|2|24
Kodak|VISION2 500T 5218|500|135|0.98|1.00|-23|33
Kodak|VISION 200T 5274|200|135|1.02|1.07|-21|26
Kodak|VISION 250D 5246|250|135|1.04|1.11|3|29
Kodak|VISION 500T 5279|500|135|1.06|1.06|-20|39
Kodak|VISION 800T 5289|800|135|1.08|1.04|-24|49
ORWO|UN54|100|135|1.13|0|0|22
ORWO|N74 Plus|400|135|1.19|0|0|40''',
'Speciality':'''Lomography|LomoChrome Purple|100|135,120|1.16|1.12|0|32
Lomography|LomoChrome Turquoise|100|135,120|1.21|1.20|0|35
Lomography|LomoChrome Metropolis|100|135,120|1.30|0.60|3|37
Lomography|LomoChrome Color 92|400|135,120|1.08|0.96|6|40
Lomography|Redscale XR|50|135,120|1.10|0.90|45|34
Rollei|Infrared 400|400|135,120|1.26|0|0|27
ADOX|CMS 20 II|20|135,120|1.32|0|0|3
ADOX|HR-50|50|135|1.20|0|0|9
Foma|Fomapan R100|100|135|1.35|0|0|18
Kodak|Technical Pan|25|135,120|1.38|0|0|4
Kodak|HIE High Speed Infrared|400|135|1.28|0|0|47
Ilford|SFX 200 Extended Red|200|135,120|1.22|0|0|29''',
'Historical':'''Kodak|Ektar 25|25|135,120|1.21|1.20|3|5
Kodak|Ektar 1000|1000|135|1.18|1.15|5|56
Kodak|Portra 160NC|160|135,120,220|0.82|0.84|4|15
Kodak|Portra 160VC|160|135,120,220|0.96|1.12|5|17
Kodak|Portra 400NC|400|135,120,220|0.86|0.86|5|28
Kodak|Portra 400VC|400|135,120,220|1.00|1.16|6|30
Kodak|Portra 400UC|400|135,120|1.12|1.30|7|31
Kodak|Vericolor III|160|135,120,220|0.80|0.85|7|23
Kodak|Plus-X 125|125|135,120|1.14|0|0|22
Agfa|APX 25|25|135,120|1.21|0|0|8
Agfa|APX 100 original|100|135,120|1.12|0|0|24
Agfa|APX 400 original|400|135,120|1.18|0|0|41
Agfa|Ultra 50|50|135,120|1.22|1.45|9|15
Agfa|Optima 100|100|135,120|1.02|1.10|4|20
Agfa|Optima 200|200|135,120|1.04|1.12|5|27
Agfa|Optima 400|400|135,120|1.07|1.09|4|36'''
}
# Exclude aliases of the same stock from the count.
exclude={'Superia Reala 100','SFX 200 Extended Red'}
rows=[]
for category,text in groups.items():
 for line in text.splitlines():
  brand,name,iso,formats,contrast,sat,warm,grain=line.split('|')
  if name in exclude:continue
  iso=int(iso);contrast=float(contrast);sat=float(sat);warm=float(warm);grain=float(grain)
  mono=sat==0;tungsten=('T ' in name or name.endswith('T') or name=='800T')
  historical=category=='Historical' or any(x in name for x in ['Kodachrome','VISION2','VISION ','Neopan 400','Neopan 1600','160NS','400H','Natura','Superia','Reala','Velvia 100F','400X','Sensia','64T','E100VS','E200','Elite','CT Precisa','Technical Pan','HIE','Plus-X 5231']) or brand=='Agfa'
  process='B&W' if mono else ('E-6' if category=='Slide' else ('ECN-2' if category=='Motion picture' else 'C-41'))
  if 'Kodachrome' in name:process='K-14'
  if 'XP2' in name:process='C-41'
  if name=='Fomapan R100':process='B&W reversal'
  source=sources.get(brand,'https://en.wikipedia.org/wiki/List_of_discontinued_photographic_films')
  if category=='Motion picture' and brand=='Kodak':source='https://www.kodak.com/en/motion/page/chronology-of-film/'
  refs=[source]
  if historical:refs.append('https://en.wikipedia.org/wiki/List_of_discontinued_photographic_films#'+brand)
  elif brand not in ['Kodak','Ilford','Kentmere']:refs.append('https://en.wikipedia.org/wiki/List_of_photographic_films#'+brand)
  use='Portraits and everyday daylight' if contrast<1 else ('Night and artificial light' if tungsten else ('Street, architecture and texture' if mono else 'Travel, foliage and landscapes'))
  traits=('Soft' if contrast<1 else 'Firm')+' contrast, '+('monochrome tones' if mono else ('restrained colour' if sat<1 else 'rich colour'))+', '+('fine' if grain<20 else 'visible')+' grain.'
  rows.append(dict(id='stock_'+re.sub('[^a-z0-9]+','_',brand.lower()+'_'+name.lower()).strip('_'),manufacturer=brand,name=name,category=category,formats=formats.split(','),iso=iso,mono=mono,balance='tungsten' if tungsten else 'daylight',process=process,status='Historical / discontinued' if historical else 'Documented commercial stock; availability varies',description=traits,bestFor=use,references=refs,rendering=dict(contrast=contrast,saturation=sat,warmth=warm,grain=grain,grainSize=min(70,18+grain*.8),knee=.72 if category in ['Colour negative','Motion picture'] else .94,black=.018 if contrast<1 else .002,halation=30 if brand=='CineStill' else (18 if name=='Phoenix 200' or 'HIE' in name else 3),bloom=8 if grain>40 else 2,redWeight=.08 if 'Ortho' in name else (.42 if 'Infrared' in name or 'SFX' in name else .25),greenShift=12 if brand=='Fujifilm' and not mono else -3)))
assert len(rows)>=120,len(rows)
doc={'schema':1,'renderingDisclaimer':'Original artistic interpretations from documented film characteristics; no proprietary LUTs or measured emulsion claims. ISO describes the stock, not phone exposure. Infrared looks do not capture infrared wavelengths.','stocks':rows}
Path('assets/catalogs/films.json').write_text(json.dumps(doc,indent=2)+'\n')
Path('lib/core/catalog/film_data.dart').write_text('// Generated by tool/build_film_catalog.py from authored catalog records.\nconst filmCatalogData = '+json.dumps(doc,ensure_ascii=False).replace('$','\\$')+';\n')
print('Film stocks:',len(rows))
