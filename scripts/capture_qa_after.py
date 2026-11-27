import os
import sys
import time

OUT_DIR = "/home/ubuntu/duoyi/evidence/screenshots/ux-audit-after-20261127"
os.makedirs(OUT_DIR, exist_ok=True)
with open(os.path.join(OUT_DIR, ".keep-screenshots"), "w") as f:
    f.write("Keep user QA verification screenshots\n")

os.environ["PLAYWRIGHT_BROWSERS_PATH"] = "/home/ubuntu/.local/share/ms-playwright"
from playwright.sync_api import sync_playwright

def enable_sem(page):
    page.evaluate("() => { const ph = document.querySelector('flt-semantics-placeholder'); if (ph) ph.click(); }")
    page.wait_for_timeout(400)

def get_sem(page):
    enable_sem(page)
    return page.evaluate("""() => {
        const out = [];
        function walk(root) {
            if (!root) return;
            for (const el of root.querySelectorAll('flt-semantics, [role], button, input')) {
                const r = el.getBoundingClientRect();
                const aria = el.getAttribute('aria-label') || '';
                const role = el.getAttribute('role') || '';
                const txt = (el.innerText || '').trim();
                if ((aria || role || txt) && r.width > 0 && r.height > 0 && r.width < 1400) {
                    out.push({
                        role, aria, txt: txt.replace(/\\n/g, ' | '),
                        x: r.x, y: r.y, w: r.width, h: r.height
                    });
                }
            }
            for (const el of root.querySelectorAll('*')) {
                if (el.shadowRoot) walk(el.shadowRoot);
            }
        }
        walk(document);
        return out;
    }""")

def find_node(nodes, *subs, exact=False):
    cands = []
    for n in nodes:
        t = ((n['txt'] or '') + ' ' + (n['aria'] or '')).lower()
        if exact:
            ok = any(n['txt'].strip().lower() == s.lower() or n['aria'].strip().lower() == s.lower() for s in subs)
        else:
            ok = all(s.lower() in t for s in subs)
        if ok:
            cands.append(n)
    if not cands:
        return None
    cands.sort(key=lambda n: n['w'] * n['h'])
    return cands[0]

def click_node(page, node, touch=False, wait_ms=1000):
    if not node:
        return False
    cx = node['x'] + node['w'] / 2
    cy = node['y'] + node['h'] / 2
    if touch:
        page.touchscreen.tap(cx, cy)
    else:
        page.mouse.click(cx, cy)
    page.wait_for_timeout(wait_ms)
    return True

print("Starting Playwright AFTER verification captures...")

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)

    # ==========================================
    # 1. Desktop Web (1440 x 900)
    # ==========================================
    print("--- Desktop Captures ---")
    d_ctx = browser.new_context(viewport={"width": 1440, "height": 900}, device_scale_factor=1)
    d_page = d_ctx.new_page()
    d_page.goto("http://127.0.0.1:8099/duoyi/", wait_until="load")
    d_page.wait_for_timeout(5000)

    # 1.1 Desktop Today
    d_page.screenshot(path=f"{OUT_DIR}/desktop-01-today.png")
    print("Captured desktop-01-today.png")

    # 1.2 Desktop Calendar
    nodes = get_sem(d_page)
    cal_btn = find_node(nodes, "日历") or find_node(nodes, "calendar")
    if cal_btn:
        click_node(d_page, cal_btn, wait_ms=1500)
    d_page.screenshot(path=f"{OUT_DIR}/desktop-02-calendar.png")
    print("Captured desktop-02-calendar.png")

    # 1.3 Desktop Almanac & Dropdown
    nodes = get_sem(d_page)
    alm_btn = find_node(nodes, "黄历") or find_node(nodes, "almanac")
    if alm_btn:
        click_node(d_page, alm_btn, wait_ms=1500)
        d_page.screenshot(path=f"{OUT_DIR}/desktop-03-almanac.png")
        print("Captured desktop-03-almanac.png")
        # Try clicking year dropdown
        nodes = get_sem(d_page)
        yr_btn = find_node(nodes, "2026") or find_node(nodes, "年")
        if yr_btn:
            click_node(d_page, yr_btn, wait_ms=1000)
            d_page.screenshot(path=f"{OUT_DIR}/desktop-03b-almanac-dropdown.png")
            print("Captured desktop-03b-almanac-dropdown.png")
            # Close by pressing escape or clicking elsewhere
            d_page.keyboard.press("Escape")
            d_page.wait_for_timeout(500)

    # 1.4 Desktop Todo
    nodes = get_sem(d_page)
    todo_btn = find_node(nodes, "待办") or find_node(nodes, "todo")
    if todo_btn:
        click_node(d_page, todo_btn, wait_ms=1500)
    d_page.screenshot(path=f"{OUT_DIR}/desktop-04-todo.png")
    print("Captured desktop-04-todo.png")

    # 1.5 Desktop Focus (Light & Dark Glass)
    nodes = get_sem(d_page)
    focus_btn = find_node(nodes, "专注") or find_node(nodes, "focus")
    if focus_btn:
        click_node(d_page, focus_btn, wait_ms=1500)
    d_page.screenshot(path=f"{OUT_DIR}/desktop-05-focus-light.png")
    print("Captured desktop-05-focus-light.png")

    # Switch theme to Dark Glass
    nodes = get_sem(d_page)
    theme_btn = find_node(nodes, "液态玻璃") or find_node(nodes, "glass") or find_node(nodes, "暗黑")
    if theme_btn:
        click_node(d_page, theme_btn, wait_ms=1000)
        d_page.screenshot(path=f"{OUT_DIR}/desktop-05b-focus-dark.png")
        print("Captured desktop-05b-focus-dark.png")

    # 1.6 Desktop Settings / Notifications
    nodes = get_sem(d_page)
    set_btn = find_node(nodes, "设置") or find_node(nodes, "settings")
    if set_btn:
        click_node(d_page, set_btn, wait_ms=1500)
        d_page.screenshot(path=f"{OUT_DIR}/desktop-06-settings.png")
        print("Captured desktop-06-settings.png")

    d_ctx.close()

    # ==========================================
    # 2. Mobile Web (390 x 844, touch)
    # ==========================================
    print("--- Mobile Captures ---")
    m_ctx = browser.new_context(
        viewport={"width": 390, "height": 844},
        device_scale_factor=2,
        has_touch=True,
        is_mobile=True,
    )
    m_page = m_ctx.new_page()
    m_page.goto("http://127.0.0.1:8099/duoyi/", wait_until="load")
    m_page.wait_for_timeout(5000)

    # 2.1 Mobile Today
    m_page.screenshot(path=f"{OUT_DIR}/mobile-01-today.png")
    print("Captured mobile-01-today.png")

    # 2.2 Mobile Todo (Empty state with card border)
    nodes = get_sem(m_page)
    todo_btn = find_node(nodes, "待办") or find_node(nodes, "todo")
    if todo_btn:
        click_node(m_page, todo_btn, touch=True, wait_ms=1500)
    m_page.screenshot(path=f"{OUT_DIR}/mobile-02-todo.png")
    print("Captured mobile-02-todo.png")

    # Try opening add task modal to inspect dropdown
    nodes = get_sem(m_page)
    add_btn = find_node(nodes, "添加") or find_node(nodes, "add") or find_node(nodes, "+")
    if add_btn:
        click_node(m_page, add_btn, touch=True, wait_ms=1200)
        m_page.screenshot(path=f"{OUT_DIR}/mobile-02b-todo-modal.png")
        print("Captured mobile-02b-todo-modal.png")
        # Try tapping quadrant / priority dropdown trigger
        nodes = get_sem(m_page)
        drop_trigger = find_node(nodes, "象限") or find_node(nodes, "重要") or find_node(nodes, "quadrant")
        if drop_trigger:
            click_node(m_page, drop_trigger, touch=True, wait_ms=1000)
            m_page.screenshot(path=f"{OUT_DIR}/mobile-02c-dropdown-sheet.png")
            print("Captured mobile-02c-dropdown-sheet.png")
        # Close modal
        m_page.keyboard.press("Escape")
        m_page.wait_for_timeout(600)

    # 2.3 Mobile Habit & Heatmap
    nodes = get_sem(m_page)
    habit_btn = find_node(nodes, "习惯") or find_node(nodes, "habit")
    if habit_btn:
        click_node(m_page, habit_btn, touch=True, wait_ms=1500)
    m_page.screenshot(path=f"{OUT_DIR}/mobile-03-habit.png")
    print("Captured mobile-03-habit.png")

    # 2.4 Mobile Calendar
    nodes = get_sem(m_page)
    cal_btn = find_node(nodes, "日历") or find_node(nodes, "calendar")
    if cal_btn:
        click_node(m_page, cal_btn, touch=True, wait_ms=1500)
    m_page.screenshot(path=f"{OUT_DIR}/mobile-04-calendar.png")
    print("Captured mobile-04-calendar.png")

    # Try tapping calendar header / solar date selector
    nodes = get_sem(m_page)
    date_header = find_node(nodes, "2026") or find_node(nodes, "11月") or find_node(nodes, "nov")
    if date_header:
        click_node(m_page, date_header, touch=True, wait_ms=1000)
        m_page.screenshot(path=f"{OUT_DIR}/mobile-04b-calendar-picker.png")
        print("Captured mobile-04b-calendar-picker.png")
        m_page.keyboard.press("Escape")
        m_page.wait_for_timeout(500)

    # 2.5 Mobile Focus (Check Pomodoro red shadow)
    nodes = get_sem(m_page)
    focus_btn = find_node(nodes, "专注") or find_node(nodes, "focus")
    if focus_btn:
        click_node(m_page, focus_btn, touch=True, wait_ms=1500)
    m_page.screenshot(path=f"{OUT_DIR}/mobile-05-focus.png")
    print("Captured mobile-05-focus.png")

    # 2.6 Mobile Mine (Check Avatar Edit Pencil)
    nodes = get_sem(m_page)
    mine_btn = find_node(nodes, "我的") or find_node(nodes, "mine") or find_node(nodes, "profile")
    if mine_btn:
        click_node(m_page, mine_btn, touch=True, wait_ms=1500)
    m_page.screenshot(path=f"{OUT_DIR}/mobile-06-mine.png")
    print("Captured mobile-06-mine.png")

    # 2.7 Mobile Birthday / Anniversaries
    nodes = get_sem(m_page)
    bday_btn = find_node(nodes, "生日") or find_node(nodes, "纪念日") or find_node(nodes, "倒数日")
    if bday_btn:
        click_node(m_page, bday_btn, touch=True, wait_ms=1500)
        m_page.screenshot(path=f"{OUT_DIR}/mobile-07-birthday.png")
        print("Captured mobile-07-birthday.png")
        # Go back to mine
        nodes = get_sem(m_page)
        back_btn = find_node(nodes, "返回") or find_node(nodes, "back")
        if back_btn:
            click_node(m_page, back_btn, touch=True, wait_ms=800)

    # 2.8 Mobile Notifications
    nodes = get_sem(m_page)
    notif_btn = find_node(nodes, "通知") or find_node(nodes, "提醒")
    if notif_btn:
        click_node(m_page, notif_btn, touch=True, wait_ms=1500)
        m_page.screenshot(path=f"{OUT_DIR}/mobile-08-notifications.png")
        print("Captured mobile-08-notifications.png")

    m_ctx.close()
    browser.close()

print(f"All AFTER screenshots successfully saved in: {OUT_DIR}")
