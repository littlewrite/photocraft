(function () {
  'use strict';

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
  const devices = ['phone', 'pad', 'desktop'];
  const labels = {
    library: '图库', projects: '项目', editor: '编辑器', adjust: '调整', filter: '滤镜',
    selection: '选区', history: '历史', 'camera-local': '本机相机',
    'camera-connect': '相机 · 发现',
    'camera-tether': '联机', 'camera-tether-noevf': '联机 · 无取景',
    camera: '联机', 'camera-noevf': '联机 · 无取景', tether: '联机',
    'tether-noevf': '联机 · 无取景', batch: '本次拍摄 · 多选', 'capture-review': '单张回放'
  };
  const tools = ['editor', 'adjust', 'filter', 'selection'];
  // Desktop originally used the frame itself as viewport; give every device the same boundary.
  if (!$('.desk-screen')) {
    const frame = $('.desk-frame');
    const host = document.createElement('div'); host.className = 'desk-screen';
    host.append(...frame.children); frame.appendChild(host);
  }
  const viewports = Object.fromEntries(devices.map(d => [d, $(`.${d === 'desktop' ? 'desk' : d}-screen`)]));
  const state = {};
  let modal = null;
  let suppressWrite = false;
  const params = new URLSearchParams(location.search);
  const media = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : { matches: false };
  let reduceMotion = media.matches || params.get('motion') === 'reduce';
  let toastTimer;

  function screen(device, route) { return typeof route === 'string' && /^[a-z-]+$/.test(route) ? $(`[data-${device}-screen="${route}"]`) : null; }
  function current(device) { return state[device].trail.at(-1); }
  function isEditor(route) { return tools.includes(route) || route === 'history'; }
  function cameraRoute(device) { return { phone: 'camera-tether', pad: 'camera', desktop: 'tether' }[device]; }
  function canonical(device, route) {
    if (route === 'library' || route === 'projects' || route === 'camera-connect') return [route];
    if (route === 'camera-local') return ['camera-connect', route];
    if (route === cameraRoute(device) || route === 'camera-noevf' || route === 'tether-noevf') return ['camera-connect', route];
    if (tools.includes(route)) return route === 'editor' ? ['library', 'editor'] : ['library', 'editor', route];
    if (route === 'history') return ['library', 'editor', 'history'];
    if (device === 'phone') {
      if (route.startsWith('camera-tether')) return ['camera-connect', route];
      if (route === 'batch' || route === 'capture-review') return ['camera-connect', 'camera-tether', route];
    }
    return ['library', route];
  }

  function toast(text) {
    const host = $('#toast');
    host.textContent = text;
    host.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => host.classList.remove('show'), 3200);
    const log = $('#review-feedback');
    if (log) log.textContent = text;
  }

  function writeURL(replace = false) {
    if (suppressWrite) return;
    const url = new URL(location.href);
    devices.forEach(d => {
      url.searchParams.set(d, current(d));
      url.searchParams.set(`${d}Size`, state[d].size);
      url.searchParams.set(`${d}Platform`, state[d].platform);
    });
    url.searchParams.set('motion', reduceMotion ? 'reduce' : 'full');
    const snapshot = Object.fromEntries(devices.map(d => [d, {
      trail: [...state[d].trail], size: state[d].size, platform: state[d].platform
    }]));
    // File previews can disallow History writes; in-memory navigation still works.
    try { history[replace ? 'replaceState' : 'pushState']({ photoCraft: snapshot }, '', url); } catch (_) { /* Host restriction. */ }
  }

  function animate(el, kind) {
    if (reduceMotion || !el.animate) return;
    if (el.getAnimations) el.getAnimations().forEach(a => a.cancel());
    const from = kind === 'back' ? -16 : kind === 'tool' ? 0 : 20;
    el.animate([
      { opacity: .45, transform: `translateX(${from}px)` },
      { opacity: 1, transform: 'translateX(0)' }
    ], { duration: kind === 'root' ? 140 : kind === 'tool' ? 120 : 220, easing: 'cubic-bezier(.2,0,0,1)' });
  }

  function render(device, kind = 'root', focus = true) {
    const s = state[device];
    const route = current(device);
    const target = screen(device, route);
    if (!target) return;
    $$(`[data-${device}-screen]`).forEach(el => {
      const active = el === target;
      el.classList.toggle('active', active);
      el.setAttribute('aria-hidden', String(!active));
      el.inert = !active;
    });
    $$(`[data-switch="${device}"] [data-screen]`).forEach(b => {
      const active = b.dataset.screen === route;
      b.classList.toggle('active', active);
      b.setAttribute('aria-pressed', String(active));
    });
    const toolbar = $(`[data-review="${device}"]`);
    if (toolbar) {
      $('[data-route-label]', toolbar).textContent = s.trail.map(r => labels[r] || r).join(' › ');
      $('[data-nav-back]', toolbar).disabled = s.trail.length < 2;
    }
    if (window.PhotoCraftPrototype.onRender) window.PhotoCraftPrototype.onRender(device, target);
    animate(target, kind);
    if (focus) {
      target.tabIndex = -1;
      target.focus({ preventScroll: true });
    }
  }

  function navigate(device, route, options = {}) {
    if (route === 'camera-dashboard') route = cameraRoute(device); // Existing review bookmarks.
    if (route === 'history' && window.PhotoCraftPrototype.openHistory) {
      if (!isEditor(current(device))) navigate(device, 'editor', { index: true });
      window.PhotoCraftPrototype.openHistory(device); return;
    }
    if (!screen(device, route)) { toast('这个页面尚未补齐，保留当前页面。'); return; }
    const s = state[device];
    if (route === current(device) && !options.index && !options.replaceDocument) return;
    const action = () => {
      if (modal) closeModal();
      const from = current(device);
      if (window.PhotoCraftPrototype.beforeRoute) window.PhotoCraftPrototype.beforeRoute(device, from, route, options);
      if (options.prepare) options.prepare();
      if (options.index) s.trail = canonical(device, route);
      else if (options.root) s.trail = [route];
      else if (tools.includes(from) && tools.includes(route) && route !== 'editor') {
        if (from !== 'editor') s.trail.pop();
        s.trail.push(route);
      } else if (s.trail.includes(route)) s.trail = s.trail.slice(0, s.trail.lastIndexOf(route) + 1);
      else s.trail.push(route);
      render(device, options.root || options.index ? 'root' : tools.includes(from) && tools.includes(route) ? 'tool' : 'push');
      writeURL();
    };
    if (!options.index && s.dirty && (options.replaceDocument || (isEditor(current(device)) && !isEditor(route)))) confirmLeave(device, action);
    else action();
  }

  function back(device) {
    if (modal) { modal.onEscape(); return; }
    const s = state[device];
    if (s.trail.length < 2) return;
    const destination = s.trail.at(-2);
    const action = () => { if (window.PhotoCraftPrototype.beforeRoute) window.PhotoCraftPrototype.beforeRoute(device, current(device), destination, { back: true }); s.trail.pop(); render(device, 'back'); writeURL(); };
    if (isEditor(current(device)) && !isEditor(destination) && s.dirty) confirmLeave(device, action);
    else action();
  }

  function confirmLeave(device, continuation) {
    openModal(device, '离开编辑器？', `<p>当前有未保存的演示调整。请选择保留草稿、放弃调整，或继续编辑。</p>
      <p class="prototype-note">原型不会写入 .pcraft 文件；草稿只在当前页面内保留，刷新后重置。</p>
      <div class="dialog-actions"><button data-dialog-action="stay">继续编辑</button><button class="danger" data-dialog-action="discard">放弃调整</button><button class="primary" data-dialog-action="draft">保留演示草稿</button></div>`, {
      stay: closeModal,
      discard: () => { state[device].dirty = false; state[device].exposure = 0; if (window.PhotoCraftPrototype.discard) window.PhotoCraftPrototype.discard(device); closeModal(); continuation(); },
      draft: () => { state[device].dirty = false; state[device].draft = true; closeModal(); continuation(); toast('演示草稿已留在当前页面内；未写入磁盘。'); }
    });
  }

  function focusables(root) { return $$('button:not(:disabled), input:not(:disabled), select, a[href], [tabindex="0"]', root).filter(el => !el.closest('[hidden]') && !el.closest('[aria-hidden="true"]') && !el.closest('[inert]')); }
  function openModal(device, title, content, actions = {}, options = {}) {
    if (modal) closeModal();
    const host = viewports[device];
    const restoreFocus = document.activeElement;
    const layer = document.createElement('div');
    layer.className = `prototype-modal${options.presentation ? ' ' + options.presentation : ''}`;
    const id = `dialog-title-${device}`;
    layer.innerHTML = `<div class="prototype-dialog ${options.wide ? 'wide' : ''}" role="dialog" aria-modal="true" aria-labelledby="${id}" tabindex="-1">
      <header><div><span class="dialog-kicker">交互演示 · 不产生真实文件</span><h3 id="${id}">${title}</h3></div><button class="dialog-close" aria-label="关闭弹层">×</button></header><div class="dialog-body">${content}</div></div>`;
    host.appendChild(layer);
    const inerted = [];
    let node = layer;
    while (node.parentElement && node.parentElement !== document.body) {
      [...node.parentElement.children].filter(sibling => sibling !== node).forEach(sibling => {
        inerted.push([sibling, sibling.inert]); sibling.inert = true;
      });
      node = node.parentElement;
    }
    modal = { device, layer, restoreFocus, inerted, onEscape: options.onEscape || closeModal, cleanup: options.cleanup };
    layer.addEventListener('click', e => {
      if (e.target === layer || e.target.closest('.dialog-close')) { if (modal) modal.onEscape(); return; }
      const b = e.target.closest('[data-dialog-action]');
      if (b && actions[b.dataset.dialogAction]) actions[b.dataset.dialogAction](b);
    });
    animate($('.prototype-dialog', layer), 'push');
    (focusables(layer)[0] || $('[role="dialog"]', layer)).focus({ preventScroll: true });
    return layer;
  }

  function closeModal() {
    if (!modal) return;
    const previous = modal;
    modal = null;
    if (previous.cleanup) previous.cleanup();
    previous.layer.remove();
    previous.inerted.forEach(([el, inert]) => { el.inert = inert; });
    if (previous.restoreFocus && previous.restoreFocus.isConnected && !previous.restoreFocus.closest('[aria-hidden="true"]')) previous.restoreFocus.focus({ preventScroll: true });
  }

  // A distinct project destination prevents the Pad rail from opening an arbitrary editor.
  const padProjects = screen('pad', 'library').cloneNode(true);
  padProjects.dataset.padScreen = 'projects';
  padProjects.classList.remove('active');
  $('.title', padProjects).innerHTML = '项目 <span>本机项目 · 按最近编辑排序</span>';
  $('.pad-albums', padProjects).remove();
  $('.pad-grid', padProjects).innerHTML = `<div class="project-list wide-projects">${$('.project-list', screen('phone', 'projects')).innerHTML}</div>`;
  $('.pad-top .text-btn', padProjects).textContent = '新建项目';
  viewports.pad.appendChild(padProjects);
  const chip = document.createElement('button');
  chip.className = 'chip'; chip.dataset.screen = 'projects'; chip.textContent = '项目';
  $('[data-switch="pad"]').appendChild(chip);

  const desktopProjects = screen('desktop', 'library').cloneNode(true);
  desktopProjects.dataset.desktopScreen = 'projects';
  desktopProjects.classList.remove('active');
  $('.desk-title', desktopProjects).textContent = '项目 · 本机示例';
  $('.desk-selectbar', desktopProjects).remove();
  $('.desk-inspector', desktopProjects).remove();
  $('.desk-body', desktopProjects).classList.add('projects-body');
  $('.desk-toolbar', desktopProjects).innerHTML = '<span class="tool-name">最近编辑的项目 · 演示</span><button class="text-btn" data-action="import">新建项目</button>';
  $('.desk-grid', desktopProjects).innerHTML = `<div class="project-list wide-projects">${$('.project-list', screen('phone', 'projects')).innerHTML}</div>`;
  $('.desk-statusbar', desktopProjects).textContent = '示例项目 · 不读取磁盘';
  $$('.side-row', desktopProjects).forEach(row => row.classList.toggle('active', row.textContent.trim().startsWith('项目')));
  viewports.desktop.appendChild(desktopProjects);
  const desktopChip = document.createElement('button');
  desktopChip.className = 'chip'; desktopChip.dataset.screen = 'projects'; desktopChip.textContent = '项目';
  $('[data-switch="desktop"]').appendChild(desktopChip);

  const specs = {
    phone: { portrait: [390, 834], compact: [375, 667], landscape: [834, 390] },
    pad: { landscape: [1024, 768], portrait: [768, 1024], split: [600, 768] },
    desktop: { full: [1280, 800], compact: [1024, 700] }
  };
  const sizeNames = { portrait: '竖屏', landscape: '横屏', compact: '紧凑窗口', split: '分屏 600', full: '标准窗口' };
  function resize(device, size) {
    if (!specs[device][size]) return;
    state[device].size = size;
    const [w, h] = specs[device][size];
    const block = $(`#${device}`);
    block.dataset.size = size;
    const frame = $(`.${device === 'desktop' ? 'desk' : device}-frame`, block);
    const viewport = viewports[device];
    const container = $(`[data-device-stage="${device}"]`);
    const available = Math.max(240, Math.min(1100, block.clientWidth || 1000));
    const scale = Math.min(1, available / (w + 24));
    frame.style.width = `${w + 24}px`;
    frame.style.height = `${h + 24}px`;
    frame.style.transform = `scale(${scale})`;
    viewport.style.width = `${w}px`; viewport.style.height = `${h}px`;
    container.style.width = `${(w + 24) * scale}px`; container.style.height = `${(h + 24) * scale}px`;
    const layout = device === 'phone' ? (w > h ? 'landscape' : 'bottom') : device === 'pad' && w < 832 ? 'bottom' : 'side';
    viewport.dataset.layout = layout;
    const label = $('[data-size-label]', $(`[data-review="${device}"]`));
    if (label) label.textContent = `${w} × ${h} 逻辑尺寸 · ${Math.round(scale * 100)}% 展示比例`;
  }

  const intro = document.createElement('section');
  intro.className = 'review-intro';
  intro.innerHTML = `<div><span class="review-version">v4.4 · 相机发现与监看</span><strong>先看页面，再走完整流程</strong><p>使用各设备上方的「场景」查看权限、断连、空内容、失败与恢复；「返回」按实际进入路径退出。照片、参数与进度均为演示，刷新后重置。</p></div>
    <label class="motion-option"><input type="checkbox" id="reduce-motion"> 减少动态效果</label><a href="interaction-spec.md">交互与落地规则 ↗</a>
    <p id="review-feedback" class="feedback-log">操作反馈会保留在这里，便于回看。</p>`;
  $('.principles').before(intro);
  $('#reduce-motion').checked = reduceMotion;
  function setReduced(value) { reduceMotion = value; document.documentElement.classList.toggle('reduce-motion', value); }
  setReduced(reduceMotion);
  $('#reduce-motion').addEventListener('change', e => { setReduced(e.target.checked); writeURL(true); });
  if (media.addEventListener) media.addEventListener('change', e => { $('#reduce-motion').checked = e.matches; setReduced(e.matches); writeURL(true); });

  devices.forEach(device => {
    const viewport = viewports[device];
    const fallback = device === 'phone' ? 'library' : 'editor';
    const requested = params.get(device);
    const initial = requested === 'camera-dashboard' ? cameraRoute(device) : requested === 'history' ? 'editor' : screen(device, requested) ? requested : fallback;
    const defaultSize = device === 'phone' ? 'portrait' : device === 'pad' ? 'landscape' : 'full';
    state[device] = { trail: canonical(device, initial), size: specs[device][params.get(`${device}Size`)] ? params.get(`${device}Size`) : defaultSize,
      platform: ['ios', 'android', 'harmony'].includes(params.get(`${device}Platform`)) ? params.get(`${device}Platform`) : 'ios',
      initialHistory: params.get(device) === 'history', dirty: false, exposure: 0, scenario: 'normal', connected: /^(camera-tether|camera(?:-noevf)?$|tether|capture-review|batch)/.test(initial), permitted: true, monitor: ['standard', 'large', 'off'].includes(params.get('monitor')) ? params.get('monitor') : initial.includes('noevf') ? 'off' : 'standard' };
    const block = $(`#${device}`);
    const stage = $('.stage', block);
    const frame = $(`.${device === 'desktop' ? 'desk' : device}-frame`, block);
    let wrapper = frame.parentElement;
    if (!wrapper.classList.contains('pad-scale') && !wrapper.classList.contains('desk-scale')) {
      wrapper = document.createElement('div'); frame.before(wrapper); wrapper.appendChild(frame);
    }
    wrapper.classList.add('device-viewport'); wrapper.dataset.deviceStage = device;
    const bar = document.createElement('div');
    bar.className = 'review-toolbar'; bar.dataset.review = device;
    bar.innerHTML = `<div class="review-controls"><button data-nav-back>← 返回</button>
      <label>尺寸 <select data-review-size aria-label="${device} 预览尺寸">${Object.keys(specs[device]).map(k => `<option value="${k}">${sizeNames[k]} · ${specs[device][k][0]}×${specs[device][k][1]}</option>`).join('')}</select></label>
      ${device !== 'desktop' ? `<label>平台 <select data-review-platform aria-label="${device} 平台规则"><option value="ios">iOS</option><option value="android">Android</option><option value="harmony">鸿蒙</option></select></label>` : '<span class="review-muted">桌面窗口</span>'}
      <label>场景 <select data-review-scenario aria-label="${device} 演示场景"><option value="normal">正常内容</option><option value="empty">图库为空</option><option value="permission">未授权相机</option><option value="connecting">连接中</option><option value="connect-error">连接失败</option><option value="disconnected">连接已断开</option><option value="no-stream">无取景流</option><option value="model">模型不可用</option><option value="batch-error">批量部分失败</option><option value="save-error">保存失败</option></select></label>
      <button data-review-reset>重置本设备</button></div><div class="review-path"><span data-route-label aria-live="polite"></span><span data-size-label></span></div><p class="platform-note"></p>`;
    stage.before(bar);
    $('[data-review-size]', bar).value = state[device].size;
    if ($('[data-review-platform]', bar)) $('[data-review-platform]', bar).value = state[device].platform;
    $('[data-nav-back]', bar).addEventListener('click', () => back(device));
    $('[data-review-size]', bar).addEventListener('change', e => { resize(device, e.target.value); writeURL(true); });
    if ($('[data-review-platform]', bar)) $('[data-review-platform]', bar).addEventListener('change', e => { state[device].platform = e.target.value; platform(device); writeURL(true); });
    $('[data-review-scenario]', bar).addEventListener('change', e => { if (window.PhotoCraftPrototype.scenario) window.PhotoCraftPrototype.scenario(device, e.target.value); });
    $('[data-review-reset]', bar).addEventListener('click', () => { if (window.PhotoCraftPrototype.reset) window.PhotoCraftPrototype.reset(device); });
    viewport.dataset.device = device;
    platform(device);
  });

  function platform(device) {
    const name = state[device].platform;
    viewports[device].dataset.platform = name;
    const note = $(`#${device} .platform-note`);
    note.textContent = device === 'desktop' ? 'Esc 先关闭弹层；宽度改变时保留当前照片、工具与参数。' : {
      ios: 'iOS：界面返回沿任务路径；边缘返回手势留给原生导航。底部保留系统安全区。',
      android: 'Android：系统返回先关闭弹层，再收起工具，最后退出任务；与上方「返回」同规则。',
      harmony: '鸿蒙：系统返回沿同一任务路径；折叠、分屏按可用宽度切换布局。'
    }[name];
  }

  document.addEventListener('keydown', e => {
    if (modal && e.key === 'Escape') { e.preventDefault(); modal.onEscape(); return; }
    if (modal && e.key === 'Tab') {
      const focus = focusables(modal.layer); const first = focus[0]; const last = focus.at(-1);
      if (!focus.length) { e.preventDefault(); return; }
      if (e.shiftKey && (document.activeElement === first || !modal.layer.contains(document.activeElement))) { e.preventDefault(); last.focus(); }
      else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
    }
    if (!modal && e.key === 'Escape') {
      const block = document.activeElement.closest('.device-block');
      if (block) { e.preventDefault(); back(block.id); }
    }
  });

  document.addEventListener('click', e => {
    const b = e.target.closest('button, [role="button"]'); if (!b || b.disabled || b.closest('.prototype-modal')) return;
    const switcher = b.closest('[data-switch]');
    if (switcher && b.dataset.screen) { navigate(switcher.dataset.switch, b.dataset.screen, { index: true }); return; }
    const viewport = b.closest('[data-device]'); if (!viewport) return;
    const device = viewport.dataset.device;
    if (b.hasAttribute('data-back')) { back(device); return; }
    if (b.hasAttribute('data-connect')) { window.PhotoCraftPrototype.connectCamera(device, { name: 'ZV-E10', transport: 'Wi-Fi', address: '192.168.5.42', id: 'wifi' }); return; }
    const route = b.getAttribute(`data-goto-${device}`);
    if (route) {
      if (window.PhotoCraftPrototype.beforeNavigate && window.PhotoCraftPrototype.beforeNavigate(device, route, b) === false) return;
      navigate(device, route, { root: b.matches('.tab, .rail button, .side-row, .camera-source-nav button') });
    }
  });

  // Browser history reviews routes; in-app/system Back additionally handles unsaved changes.
  window.addEventListener('popstate', e => {
    if (!e.state || !e.state.photoCraft) return;
    closeModal(); suppressWrite = true;
    devices.forEach(device => {
      const saved = e.state.photoCraft[device];
      if (!saved || !Array.isArray(saved.trail) || !saved.trail.every(r => screen(device, r))) return;
      Object.assign(state[device], saved);
      $('[data-review-size]', $(`[data-review="${device}"]`)).value = saved.size;
      const p = $('[data-review-platform]', $(`[data-review="${device}"]`)); if (p) p.value = saved.platform;
      resize(device, saved.size); platform(device); render(device, 'back', false);
    });
    suppressWrite = false;
  });

  let resizeTimer;
  window.addEventListener('resize', () => { clearTimeout(resizeTimer); resizeTimer = setTimeout(() => devices.forEach(d => resize(d, state[d].size)), 80); });
  window.PhotoCraftPrototype = { $, $$, devices, state, screen, current, navigate, back, render, resize, platform, toast, openModal, closeModal, cameraRoute, writeURL,
    get modal() { return modal; }, get reducedMotion() { return reduceMotion; } };
  devices.forEach(d => { resize(d, state[d].size); render(d, 'root', false); });
  writeURL(true);
})();
