"""Render the feature index boards at 1 pixel per point. Print layout warnings."""
from pathlib import Path
import sys
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parent
target = root.parent / 'flows'
target.mkdir(exist_ok=True)
with sync_playwright() as pw:
    browser = pw.chromium.launch()
    page = browser.new_page(viewport={'width': 402, 'height': 874})
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.goto((root/'flows.html').as_uri())
    if errors:
        raise RuntimeError(errors)
    names = page.evaluate('Object.keys(boards)')
    for name in sys.argv[1:] or names:
        warnings = page.evaluate("""async id => {
          paint(id)
          await document.fonts.ready
          await Promise.all([...document.images].map(img=>img.decode()))
          const rect=e=>e.getBoundingClientRect()
          const items=[...main.children].filter(e=>getComputedStyle(e).position!=='absolute')
          const dock=main.querySelector('.shelf:not(:empty),main>footer')
          const end=rect(items.at(-1)).bottom, limit=dock?rect(dock).top:840
          const wide=[...main.querySelectorAll('.line,.band,.bubble,.field,.nav,.person,section,.note,.banner,.spec,.dialog,.panel,.strip')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>e.className)
          const out=[...main.querySelectorAll('.overlay .sheet>:last-child,.empty,.overlay .pop,.overlay .dialog')].some(x=>rect(x).bottom>845||rect(x).top<60)
          return [Math.round(end),Math.round(limit),wide,out]
        }""", name)
        end, limit, wide, out = warnings
        if (end > limit and end != 874) or wide or out:
            print(name, warnings)
        page.screenshot(path=target/(name+'.png'))
    if errors:
        raise RuntimeError(errors)
    print('Exported', len(sys.argv[1:] or names), 'of', len(names))
    browser.close()
