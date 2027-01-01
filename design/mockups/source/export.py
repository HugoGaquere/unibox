"""Export final artboards from local sources using Playwright for Python."""
from pathlib import Path
import sys
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parent
dark = ['inbox', 'chat', 'search', 'settings', 'group', 'disconnected']
with sync_playwright() as pw:
    browser = pw.chromium.launch()
    page = browser.new_page(viewport={"width":402, "height":874}, device_scale_factor=2)
    page.on('pageerror', lambda error: print(error))
    url = (root/'screens.html').as_uri()
    page.goto(url)
    light = page.evaluate('Object.keys(screens)')
    for screen_id in sys.argv[1:] or (['light/'+p for p in light]+['dark/'+p for p in dark]):
        page.goto(url+'?'+screen_id)
        page.evaluate('document.fonts.ready')
        page.wait_for_timeout(80)
        print(screen_id, page.evaluate("""() => {
          const content = [...main.children].filter(x=>!['absolute','fixed'].includes(getComputedStyle(x).position)).pop()
          const footer = main.querySelector("aside,footer")
          const over = [...main.querySelectorAll('div,header,section,small,span')].filter(e=>e.scrollWidth-e.clientWidth>2 && e.clientWidth).map(e=>e.className)
          return [Math.round(content.getBoundingClientRect().bottom),footer?footer.getBoundingClientRect().top:840,over]
        }"""))
        page.screenshot(path=root.parent/(screen_id+'.png'))
    if len(sys.argv)==1:
        page = browser.new_page(viewport={"width":1024,"height":1024})
        icon = root.parents[1]/'icon'/'unibox.svg'
        page.goto(icon.as_uri())
        page.screenshot(path=icon.with_suffix('.png'))
    browser.close()
