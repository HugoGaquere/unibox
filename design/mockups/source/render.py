"""Run with Playwright for Python and its bundled Chromium installed."""
from pathlib import Path
import sys
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parent
screens = sys.argv[1:] or ['a-inbox', 'a-chat', 'b-inbox', 'b-chat']
with sync_playwright() as pw:
    browser = pw.chromium.launch()
    page = browser.new_page(viewport={"width":402,"height":874},device_scale_factor=3)
    for screen in screens:
        page.goto((root/'directions.html').as_uri()+'?'+screen)
        page.evaluate('document.fonts.ready')
        page.wait_for_timeout(160)
        print(screen,page.evaluate("""() => [...document.querySelectorAll('.scope span, .row, .timeline, .snippet span, footer, .bubble, .turn')].map(e=>{
        const {x,y,width,height}=e.getBoundingClientRect();return [e.className,...[x,y,width,height].map(Math.round),e.scrollWidth-e.clientWidth]})"""))
        page.screenshot(path=root.parent/'directions'/f'{screen}.png')
    browser.close()
