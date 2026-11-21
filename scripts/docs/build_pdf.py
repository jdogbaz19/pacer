# Turns a docs Markdown file into print-ready HTML for html2pdf: app icon above the title, images resolved
# relative to the Markdown file. Usage: build_pdf.py <file.md> <out.html>
import sys, os, re, markdown
src, out = sys.argv[1], sys.argv[2]
icon = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Branding", "AppIcon-1024.png")
base = os.path.dirname(os.path.abspath(src))
md = open(src).read()
body = markdown.markdown(md, extensions=["tables", "fenced_code", "md_in_html"])
# Relative image paths become absolute file URLs; width="N" becomes a CSS width in points.
body = re.sub(r'src="(?!file:)([^"]+)"', lambda m: f'src="file://{os.path.join(base, m.group(1))}"', body)
body = re.sub(r'<img ([^>]*?)width="(\d+)"', r'<img \1style="width:\2px"', body)
body = re.sub(r'<h1>(.*?)</h1>', f'<div class="hero"><img src="file://{os.path.abspath(icon)}"></div><h1>\\1</h1>', body, count=1)
# Keep a heading that is directly followed by a table on the same page as the table.
# Keep each heading on the same page as the block after it (WebKit ignores page-break-after on headings). A
# list is held together only with its first item, so long lists can still split across pages.
def keep_with_next(m):
    heading, block = m.group(1), m.group(2)
    if block.startswith(("<ul", "<ol")):
        tag = block[1:3]
        first = re.match(rf'<{tag}>\s*(<li>.*?</li>)(.*)</{tag}>$', block, re.S)
        if first and first.group(2).strip():
            # Split the list in two, styled to read as one.
            return (f'<div style="page-break-inside:avoid">{heading}<{tag} class="head">{first.group(1)}</{tag}></div>'
                    f'<{tag} class="rest"{" start=2" if tag == "ol" else ""}>{first.group(2)}</{tag}>')
    return f'<div style="page-break-inside:avoid">{heading}{block}</div>'
body = re.sub(r'(<h[23]>.*?</h[23]>)\s*(<(p|div|table|pre)\b.*?</\3>|<(ul|ol)>.*?</\4>)', keep_with_next, body, flags=re.S)
css = """*{-webkit-print-color-adjust:exact;print-color-adjust:exact}
body{font-family:-apple-system,Helvetica,sans-serif;font-size:10.5pt;line-height:1.5;color:#222;margin:0}
.hero{text-align:center}.hero img{width:96px;height:96px;border-radius:21px}
h1{font-size:22pt;text-align:center;margin:6pt 0 2pt}
.byline{text-align:center;font-size:11pt;color:#666;margin:0 0 14pt}
ul.head,ol.head{margin-bottom:0}ul.rest,ol.rest{margin-top:0}
h2{font-size:15pt;margin:20pt 0 6pt;border-bottom:1px solid #ccc;padding-bottom:3pt;page-break-after:avoid}
h3{font-size:12pt;margin:12pt 0 4pt;page-break-after:avoid}
p em:only-child{color:#666}
table{border-collapse:collapse;width:100%;margin:6pt 0}th,td{border:1px solid #c8c8c8;padding:4pt 6pt;text-align:left;vertical-align:top;font-size:9.5pt}th{background:#f0f0f0}tr{page-break-inside:avoid}table{page-break-inside:avoid}
code,pre{font-family:Menlo,monospace;font-size:9pt;background:#f4f4f4}pre{padding:8pt;white-space:pre-wrap}li{margin:2pt 0}
.fig,.pair{text-align:center;margin:10pt 0 4pt;page-break-inside:avoid}.pair img{margin:0 8px;vertical-align:top}
.cap{text-align:center;font-size:9pt;color:#777;margin-bottom:8pt}"""
open(out, "w").write(f"<html><head><meta charset='utf-8'><style>{css}</style></head><body>{body}</body></html>")
