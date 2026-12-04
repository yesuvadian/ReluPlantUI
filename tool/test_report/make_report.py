# Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
"""Builds the Word test report for one chunk from flutter test JSON logs and screenshots.

Usage: make_report.py <chunk.json> <results_dir> <out.docx>
chunk.json: {"id","title","scope","endpoints":[...],"results":{"unit":"file","mock":"file","live":"file"},"shots":"dir"}
Result files are 'flutter test --reporter json' output. Screenshot names starting with mock- or live- go to that section.
"""
import datetime
import json
import sys
from pathlib import Path

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor

YEAR = datetime.date.today().year
NOTICE = f'Copyright (c) {YEAR} ReLU Technologies Private Limited. All rights reserved.'


def parse(path):
    """-> list of (name, status) from a JSON-reporter log; skipped tests are reported as skipped."""
    names, out = {}, []
    for line in Path(path).read_text(encoding='utf-8', errors='replace').splitlines():
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if e.get('type') == 'testStart' and 'test' in e:
            t = e['test']
            if not t['name'].startswith('loading ') and 'tearDown' not in t['name']:
                names[t['id']] = t['name']
        elif e.get('type') == 'testDone' and e.get('testID') in names and not e.get('hidden'):
            status = 'SKIPPED' if e.get('skipped') else ('PASS' if e['result'] == 'success' else 'FAIL')
            out.append((names[e['testID']], status))
    return out


def footer(doc):
    for s in doc.sections:
        p = s.footer.paragraphs[0]
        p.text = NOTICE
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        for r in p.runs:
            r.font.size = Pt(8)


def shade(cell, hex_color):
    pr = cell._tc.get_or_add_tcPr()
    el = OxmlElement('w:shd')
    el.set(qn('w:val'), 'clear')
    el.set(qn('w:fill'), hex_color)
    pr.append(el)


def results_table(doc, rows):
    t = doc.add_table(rows=1, cols=3)
    t.style = 'Table Grid'
    for c, h in zip(t.rows[0].cells, ('#', 'Test', 'Result')):
        c.text = h
        shade(c, 'D9E2F3')
    for i, (name, status) in enumerate(rows, 1):
        cells = t.add_row().cells
        cells[0].text, cells[1].text, cells[2].text = str(i), name, status
        shade(cells[2], {'PASS': 'C6EFCE', 'FAIL': 'FFC7CE'}.get(status, 'FFEB9C'))


def main(chunk_file, results_dir, out_file):
    chunk = json.loads(Path(chunk_file).read_text(encoding='utf-8'))
    base = Path(results_dir)
    doc = Document()
    phase = f" ({chunk['document_phase']})" if chunk.get('document_phase') else ''
    doc.add_heading(f"{chunk['id']}{phase} - {chunk['title']}", 0)
    doc.add_paragraph(f'Generated {datetime.datetime.now():%Y-%m-%d %H:%M}. App: ReluPlantUI. '
                      f'Live runs: Windows desktop against ReluPlantAPI and its database.')
    doc.add_heading('Scope', 1)
    doc.add_paragraph(chunk['scope'])
    if chunk.get('endpoints'):
        doc.add_heading('API endpoints used', 2)
        for ep in chunk['endpoints']:
            doc.add_paragraph(ep, style='List Bullet')

    totals = {'PASS': 0, 'FAIL': 0, 'SKIPPED': 0}
    sections = []
    for key, label in (('unit', 'Unit and widget tests (mock)'), ('mock', 'Integration tests (mock API, Windows desktop)'),
                       ('live', 'Integration tests (live API, Windows desktop)')):
        f = chunk.get('results', {}).get(key)
        rows = parse(base / f) if f and (base / f).exists() else []
        for _, s in rows:
            totals[s] += 1
        sections.append((key, label, rows))

    doc.add_heading('Summary', 1)
    verdict = 'ALL PASSED' if totals['FAIL'] == 0 and totals['PASS'] > 0 else 'FAILURES PRESENT'
    doc.add_paragraph(f"{verdict}: {totals['PASS']} passed, {totals['FAIL']} failed, {totals['SKIPPED']} skipped.")

    shots = sorted(Path(base / chunk['shots']).glob('*.png')) if chunk.get('shots') else []
    for key, label, rows in sections:
        doc.add_heading(label, 1)
        if rows:
            results_table(doc, rows)
        else:
            doc.add_paragraph('No results recorded.')
        mine = [s for s in shots if s.name.startswith(key + '-')]
        for s in mine:
            doc.add_paragraph(s.stem).runs[0].font.color.rgb = RGBColor(0x40, 0x40, 0x40)
            doc.add_picture(str(s), width=Inches(6.0))
    footer(doc)
    doc.save(out_file)
    print(f'{out_file}: {totals}')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3])
