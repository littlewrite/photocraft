(function () {
  'use strict';

  const P = window.PhotoCraftPrototype;
  const { $, $$, state, devices, screen, current, navigate, render, toast, openModal, closeModal } = P;
  const signed = n => `${n > 0 ? '+' : ''}${Number(n).toFixed(1)}`;
  const viewport = d => $(`[data-device="${d}"]`);
  const deviceOf = el => el.closest('[data-device]')?.dataset.device;
  const routeOf = (d, el) => el.closest(`[data-${d}-screen]`)?.getAttribute(`data-${d}-screen`);
  const camera = route => /camera|tether/.test(route);
  const editor = route => ['editor', 'adjust', 'selection', 'filter', 'history'].includes(route);
  const escape = text => String(text).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
  const scenarioLabels = { normal: '正常内容', empty: '图库为空', permission: '未授权相机', connecting: '连接中', 'connect-error': '连接失败', disconnected: '连接已断开', 'no-stream': '无取景流', model: '模型不可用', 'batch-error': '批量部分失败', 'save-error': '保存失败' };

  function action(button, name) {
    button.dataset.action = name;
    ['phone', 'pad', 'desktop'].forEach(d => button.removeAttribute(`data-goto-${d}`));
  }

  function makeInteractive(el, label) {
    if (el.tagName !== 'BUTTON') { el.setAttribute('role', 'button'); el.tabIndex = 0; }
    if (label) el.setAttribute('aria-label', label);
  }

  // Reuse the existing cards and chrome; navigation has a single owner in navigation.js.
  devices.forEach(d => {
    const host = viewport(d);
    state[d].photo = 'photos/portrait.jpg';
    state[d].photoName = '花田';
    state[d].exposure = .3;
    state[d].savedExposure = .3;
    state[d].captures = 0;
    state[d].cameraDevice = { name: 'ZV-E10', transport: 'Wi-Fi', address: '192.168.5.42', id: 'wifi' };
    state[d].pendingCamera = null; state[d].cameraFilter = 'all'; state[d].discoveryEmpty = false;
    state[d].params = { 曝光: .3, 对比度: 0, 高光: -20, 阴影: 15, 饱和度: 5, 色温: 10, 清晰度: 8, 降噪: 12, 滤镜: '原片', 裁剪: '原比例' };
    state[d].pending = null;
    state[d].activeParam = '曝光'; state[d].activeTool = '调整';
    state[d].steps = [{ name: '打开示例照片', exposure: .3, params: structuredClone(state[d].params) }];
    state[d].step = 0;
    state[d].savedStep = state[d].step;
    $$(`[data-${d}-screen]`, host).forEach(page => {
      const route = page.getAttribute(`data-${d}-screen`);
      const banner = document.createElement('div'); banner.className = 'scenario-banner'; banner.hidden = true; if (route === 'camera-connect') $('.camera-discovery-content', page).prepend(banner); else page.appendChild(banner);
      $$('.photo-cell, .project-card, .album-row, .dash-thumb', page).forEach(card => {
        makeInteractive(card);
        card.setAttribute(`data-goto-${d}`, 'editor');
        if (!card.getAttribute('aria-label')) card.setAttribute('aria-label', `${card.textContent.trim() || '照片'} · 打开编辑`);
      });
      $$('.rail button', page).forEach(b => {
        const label = b.textContent.trim();
        if (label === '项目') b.setAttribute(`data-goto-${d}`, 'projects');
      });
      $$('.side-row', page).forEach(row => {
        makeInteractive(row);
        const text = row.textContent.trim();
        if (text.startsWith('图库')) row.setAttribute(`data-goto-${d}`, 'library');
        else if (/^项目\d*$/.test(text)) row.setAttribute(`data-goto-${d}`, 'projects');
        else if (text.includes('联机') || text === '相机') row.setAttribute(`data-goto-${d}`, 'camera-connect');
        else if (text.startsWith('导入')) action(row, 'import');
        else if (text.startsWith('断开')) action(row, 'disconnect');
        else if (text.startsWith('重新扫描')) action(row, 'camera-discover');
        else if (text.startsWith('设备信息') || text.startsWith('ZV-E10')) action(row, 'device-info');
        else if (/花田|街拍|山湖/.test(text)) { row.dataset.photo = text.startsWith('街拍') ? 'street' : text.startsWith('山湖') ? 'landscape' : 'portrait'; row.setAttribute(`data-goto-${d}`, 'editor'); }
        else action(row, 'device-info');
      });
      $$('button', page).forEach(b => {
        const icon = $('use', b)?.getAttribute('href');
        const text = b.textContent.trim();
        if (b.dataset.action?.startsWith('camera-')) return;
        if (icon === '#i-back' || text === '返回' || text === '退出' || text === '收起' || (text === '取消' && route === 'batch') || (icon === '#i-close' && ['camera-local', 'camera-connect'].includes(route))) {
          ['phone', 'pad', 'desktop'].forEach(dev => b.removeAttribute(`data-goto-${dev}`));
          b.dataset.back = ''; b.setAttribute('aria-label', text || '返回上一页');
        } else if (text === '完成') action(b, 'save');
        else if (text === '导出' || icon === '#i-share') action(b, 'export');
        else if (text === '连接' && route === 'camera-connect') { b.removeAttribute('data-goto-phone'); b.dataset.connect = ''; }
        else if (icon === '#i-undo') action(b, 'undo');
        else if (icon === '#i-redo') action(b, 'redo');
        else if (icon === '#i-gear' || text === '设置' || text === '相机设置') action(b, camera(route) && route !== 'camera-connect' ? 'device-info' : 'settings');
        else if (text === '断开') action(b, 'disconnect');
        else if (b.matches('.import-row') || text === '导入' || text === '新建项目') action(b, 'import');
        else if (text === '全选') action(b, 'select-all');
        else if (b.matches('.shutter, .big-shutter')) action(b, 'capture');
        else if (b.matches('.s1-btn')) action(b, 'focus');
        else if (b.matches('.f-look, .preset')) action(b, 'look');
        else if (b.matches('.dock-close, .pad-dock .dock-head .icon-btn')) action(b, 'collapse');
        if (!b.getAttribute('aria-label') && !text) b.setAttribute('aria-label', ({ '#i-search': '搜索', '#i-more': '更多选项', '#i-eye': '显示预览', '#i-close': '关闭', '#i-camera': '拍摄' })[icon] || '查看操作说明');
      });
      if (editor(route)) {
        $$('.param-slider input, .slider-row input', page).forEach(input => {
          const row = input.closest('.param-slider, .slider-row');
          const label = $('label, header span', row)?.textContent.trim() || '曝光';
          input.dataset.editParam = label;
          input.setAttribute('aria-label', label);
          if (label === '曝光') input.dataset.demoExposure = '';
          const output = $('b', row); if (output) output.dataset.paramValue = label;
        });
        $$('.param-chips button', page).forEach(b => { b.dataset.paramChoice = b.textContent.trim() === '饱和' ? '饱和度' : b.textContent.trim(); });
      }
    });
    const reset = document.createElement('button'); reset.className = 'review-demo-link'; reset.textContent = '走一遍编辑流程';
    reset.addEventListener('click', () => { P.scenario(d, 'normal'); navigate(d, 'library', { index: true }); });
    $(`[data-review="${d}"] .review-controls`).appendChild(reset);
  });

  function historyRows(d) {
    return state[d].steps.map((step, i) => `<button class="hist-item${i === state[d].step ? ' current' : i > state[d].step ? ' future' : ''}" data-dialog-action="history-${i}" data-history-index="${i}" aria-current="${i === state[d].step ? 'step' : 'false'}" ${state[d].pending ? 'disabled' : ''}><span class="hist-dot"></span><span class="hist-body"><strong>${escape(step.name)}</strong><small>${i > state[d].step ? '可重做；新操作将替换后续步骤' : i === state[d].step ? '当前步骤' : '点击回到此步'}</small></span>${i === state[d].step ? '<span class="hist-flag">当前</span>' : ''}</button>`).join('');
  }
  function syncHistory(d) {
    $$('.hist-list', viewport(d)).forEach(list => {
      const focus = list.contains(document.activeElement) ? document.activeElement.dataset.historyIndex : null;
      list.innerHTML = historyRows(d);
      if (focus != null) $(`[data-history-index="${focus}"]`, list)?.focus({ preventScroll: true });
    });
  }
  function openHistory(d) {
    const pending = state[d].pending;
    const actions = Object.fromEntries(state[d].steps.map((_, i) => [`history-${i}`, () => moveHistory(d, i - state[d].step)]));
    actions.apply = () => { applyPending(d); openHistory(d); };
    actions.cancel = () => { cancelPending(d); openHistory(d); };
    const layer = openModal(d, '操作历史', `${pending ? '<div class="history-pending"><p>有尚未应用的预览，请先选择：</p><button data-dialog-action="cancel">取消预览</button><button class="primary" data-dialog-action="apply">应用后查看</button></div>' : '<p class="history-hint">点击步骤回退，画布同步预览</p>'}<div class="hist-list">${historyRows(d)}</div>`, actions, { presentation: d === 'phone' ? 'history-popover' : 'history-drawer' });
    $('.dialog-kicker', layer).textContent = '当前作品';
    $('.dialog-close', layer).setAttribute('aria-label', '收起操作历史');
  }
  P.openHistory = openHistory;

  function updateEdits(d) {
    const s = state[d];
    $$('.param-slider', viewport(d)).forEach(row => {
      const input = $('input', row), label = $('label', row), output = $('b', row);
      const key = s.activeParam, exposure = key === '曝光';
      input.dataset.editParam = key; input.min = exposure ? -2 : -100; input.max = exposure ? 2 : 100; input.step = exposure ? .1 : 1;
      if (exposure) input.dataset.demoExposure = ''; else delete input.dataset.demoExposure;
      input.setAttribute('aria-label', key); label.textContent = key; output.dataset.paramValue = key;
    });
    $$('[data-param-choice]', viewport(d)).forEach(b => { const selected = b.dataset.paramChoice === s.activeParam; b.classList.toggle('on', selected); b.setAttribute('aria-pressed', String(selected)); });
    $$('.preset, .f-look', viewport(d)).forEach(b => { const selected = b.textContent.trim() === s.params.滤镜; b.classList.toggle('on', selected); b.classList.toggle('active', selected); b.setAttribute('aria-pressed', String(selected)); });
    $$('[data-crop-ratio]', viewport(d)).forEach(b => { const selected = b.dataset.cropRatio === s.params.裁剪; b.classList.toggle('on', selected); b.setAttribute('aria-pressed', String(selected)); });
    $$('[data-demo-exposure]', viewport(d)).forEach(input => { input.value = s.exposure; });
    $$('[data-exposure-value]', viewport(d)).forEach(value => { value.textContent = `${signed(s.exposure)} EV`; });
    $$('[data-edit-param]', viewport(d)).forEach(input => { input.value = s.params[input.dataset.editParam] ?? 0; });
    $$('[data-param-value]', viewport(d)).forEach(output => { const key = output.dataset.paramValue; output.textContent = key === '曝光' ? `${signed(s.exposure)} EV` : String(s.params[key] ?? 0); });
    $$('[data-preview-status]', viewport(d)).forEach(label => { label.textContent = s.pending ? '预览中 · 尚未计入历史' : s.dirty ? '调整已应用 · 作品尚未保存' : '拖动只预览，应用或切换工具时记录一次'; });
    $$('[data-action="apply-adjust"], [data-action="cancel-adjust"]', viewport(d)).forEach(b => { b.disabled = !s.pending; });
    $$('[data-save-label]', viewport(d)).forEach(label => { label.textContent = s.dirty ? '演示草稿 · 未保存' : s.draft ? '演示草稿 · 页面内保留' : '示例已保存'; });
    $$('[data-action="undo"]', viewport(d)).forEach(b => { b.disabled = s.step === 0 && !s.pending; });
    $$('[data-action="redo"]', viewport(d)).forEach(b => { b.disabled = s.step >= s.steps.length - 1; });
    $$('.editor-stage .edited, .pad-canvas .edited, .desk-canvas .edited, .f-photo img', viewport(d)).forEach(img => {
      img.src = s.photo; img.style.filter = `brightness(${Math.pow(2, s.exposure * .5)}) contrast(${1 + s.params.对比度 / 200}) saturate(${1 + s.params.饱和度 / 100}) ${s.params.滤镜 === '黑白' ? 'grayscale(1)' : s.params.滤镜 === '暖调' ? 'sepia(.3)' : ''}`;
      img.style.clipPath = s.params.裁剪 === '1:1' ? 'inset(15% 0)' : s.params.裁剪 === '4:5' ? 'inset(7% 0)' : '';
    });
    $$('.editor-title strong', viewport(d)).forEach(title => { title.textContent = s.photoName; });
    $$('[data-history-count]', viewport(d)).forEach(label => { label.textContent = `${s.step + 1} / ${s.steps.length} 步`; });
    syncHistory(d);
  }

  function beginPreview(d) {
    const s = state[d];
    if (!s.pending) s.pending = { params: structuredClone(s.params), exposure: s.exposure, dirty: s.dirty, draft: s.draft, tool: s.activeTool };
  }
  function normalizePreview(d) {
    const s = state[d];
    if (s.pending && JSON.stringify(s.params) === JSON.stringify(s.pending.params)) {
      s.dirty = s.pending.dirty; s.draft = s.pending.draft; s.pending = null;
    } else if (s.pending) { s.dirty = true; s.draft = false; }
    updateEdits(d);
  }
  function applyPending(d) {
    const s = state[d]; if (!s.pending) return false;
    const changed = Object.keys(s.params).filter(k => s.params[k] !== s.pending.params[k]);
    const name = changed.map(k => `${k} ${k === '曝光' ? signed(s.params[k]) + ' EV' : s.params[k]}`).join(' · ');
    s.pending = null;
    if (changed.length) commitEdit(d, name);
    return changed.length > 0;
  }
  function cancelPending(d) {
    const s = state[d]; if (!s.pending) return;
    Object.assign(s, { params: s.pending.params, exposure: s.pending.exposure, dirty: s.pending.dirty, draft: s.pending.draft, pending: null });
    updateEdits(d);
  }
  function commitEdit(d, name) {
    const s = state[d];
    s.steps = s.steps.slice(0, s.step + 1);
    s.steps.push({ name, exposure: s.exposure, params: structuredClone(s.params) }); s.step = s.steps.length - 1;
    s.dirty = true; s.draft = false; updateEdits(d);
  }
  P.beforeRoute = (d, from, to, options) => {
    if (editor(from) && editor(to) && from !== to && !options.replaceDocument) {
      const nextTool = { editor: '调整', adjust: '调整', filter: '滤镜', selection: '选区' }[to] || state[d].activeTool;
      if (nextTool !== state[d].activeTool || (options.back && from !== 'editor')) applyPending(d);
      state[d].activeTool = nextTool;
    }
  };

  P.discard = d => {
    const s = state[d];
    s.pending = null; s.exposure = s.savedExposure; s.step = s.savedStep;
    s.params = structuredClone(s.savedSteps[s.savedStep].params);
    if (s.savedSteps) s.steps = s.savedSteps.map(step => ({ ...step }));
    s.draft = false; updateEdits(d);
  };
  devices.forEach(d => { state[d].savedSteps = state[d].steps.map(step => ({ ...step })); });

  function setScenario(d, name) {
    closeModal();
    if (name === 'normal') {
      Object.assign(state[d], { scenario: 'normal', permitted: true, connected: true });
      render(d, 'root', false); return;
    }
    const destination = name === 'empty' ? 'library' : name === 'permission' ? (d === 'phone' ? 'camera-local' : P.cameraRoute(d)) : ['connecting', 'connect-error'].includes(name) ? 'camera-connect' : ['disconnected', 'no-stream'].includes(name) ? P.cameraRoute(d) : ['save-error', 'model'].includes(name) ? (d === 'phone' ? 'adjust' : 'editor') : d === 'phone' ? 'batch' : P.cameraRoute(d);
    const apply = () => {
      state[d].scenario = name;
      if (name === 'connecting') state[d].pendingCamera = { ...state[d].cameraDevice };
      state[d].permitted = name !== 'permission';
      state[d].connected = !['disconnected', 'connecting', 'connect-error', 'permission'].includes(name);
      render(d, 'root', false);
      if (name === 'save-error') saveDialog(d, false);
      if (name === 'batch-error') batchDialog(d, '批量导出', true);
    };
    if (current(d) !== destination && editor(current(d)) && state[d].dirty && !editor(destination)) {
      // Review controls preserve the document draft when switching to another scenario.
      state[d].draft = true;
    }
    navigate(d, destination, { index: true }); apply();
  }
  P.scenario = setScenario;

  function bannerContent(d, route) {
    const s = state[d];
    if (s.scenario === 'empty' && route === 'library') return '<strong>还没有照片</strong><span>从一张照片开始，项目会保留图层和调整。</span><button data-action="import">导入示例照片</button>';
    if (s.scenario === 'permission' && camera(route)) return '<strong>允许访问相机后才能拍摄</strong><span>说明用途后再请求权限。此处只模拟授权，不调用系统相机。</span><button data-action="grant">模拟允许</button><button data-action="library">先浏览图库</button>';
    if (s.scenario === 'connecting' && camera(route)) return `<strong><span class="state-spinner" aria-hidden="true"></span>正在连接 ${escape(s.pendingCamera?.name || '相机')}…</strong><span>等待机身确认 · 演示状态可主动结束</span><button data-action="connect-ok">模拟连接成功</button><button data-action="connect-fail">模拟连接失败</button><button data-action="connect-cancel">取消连接</button>`;
    if (s.scenario === 'connect-error' && route === 'camera-connect') return '<strong>连接未成功</strong><span>机身未确认连接。请检查网络、数据线和远程控制模式后重试。</span><button data-action="camera-retry">重试连接</button><button data-action="camera-scan">重新查找</button>';
    if (s.scenario === 'disconnected' && camera(route)) return '<strong>连接已断开</strong><span>拍摄暂不可用；已取回的照片仍可回放、编辑和导出。</span><button data-action="reconnect">重新连接</button><button data-action="library">查看已有照片</button>';
    if (s.scenario === 'no-stream' && camera(route)) return '<strong>暂时没有实时取景</strong><span>连接仍在，可拍摄并查看已取回的照片。不会把静态照片当成直播。</span><button data-action="stream">模拟恢复取景</button>';
    if (s.scenario === 'model' && editor(route)) return '<strong>人物模型暂不可用</strong><span>保留当前编辑；普通曝光和批量参数仍可用。</span><button data-action="restore-model">模拟模型就绪</button>';
    if (s.scenario === 'save-error' && editor(route)) return '<strong>上次保存失败 · 演示</strong><span>保留全部调整，可重试或改存副本。</span><button data-action="save">重新保存</button>';
    return '';
  }

  function applyMonitor(d, page, mode) {
    state[d].monitor = mode;
    page.classList.toggle('monitor-large', mode === 'large'); page.classList.toggle('monitor-off', mode === 'off');
    $$('[data-monitor-mode]', page).forEach(b => { b.classList.toggle('on', b.dataset.monitorMode === mode); b.setAttribute('aria-pressed', String(b.dataset.monitorMode === mode)); });
    const panel = $('[data-panel-monitor]', page); const off = $('[data-monitor-off]', page);
    if (panel) panel.hidden = mode === 'off';
    if (off) off.hidden = mode !== 'off';
    $$('[data-monitor-toggle]', page).forEach(b => { b.classList.toggle('on', mode !== 'off'); b.setAttribute('aria-pressed', String(mode !== 'off')); });
  }

  P.onRender = (d, page) => {
    const s = state[d]; const route = current(d);
    $('[data-review-scenario]', $(`[data-review="${d}"]`)).value = s.scenario;
    if (route === 'camera-connect') renderDiscovery(d, page);
    $$('[data-camera-identity]', page).forEach(el => { el.textContent = `${s.cameraDevice.name} · ${s.cameraDevice.transport}`; });
    $$('[data-camera-name]', page).forEach(el => { el.textContent = s.cameraDevice.name; });
    $$('[data-camera-link]', page).forEach(el => { el.textContent = s.cameraDevice.transport; });
    const content = bannerContent(d, route);
    const banner = $('.scenario-banner', page); banner.innerHTML = content; banner.hidden = !content;
    page.classList.toggle('empty-state', s.scenario === 'empty' && route === 'library');
    const blocked = camera(route) && (s.scenario === 'permission' || (route !== 'camera-local' && !s.connected));
    page.classList.toggle('camera-blocked', blocked);
    page.classList.toggle('stream-unavailable', s.scenario === 'no-stream' && camera(route));
    $$('.shutter, .big-shutter, .s1-btn', page).forEach(b => { b.disabled = blocked || !s.permitted; });
    $$('[data-recipe-once], [data-recipe], [data-advice], .advice-card button', page).forEach(b => { b.setAttribute('aria-disabled', String(s.scenario === 'model')); });
    if (camera(route)) applyMonitor(d, page, s.monitor);
    const status = $('.dash-conn', page);
    if (status) {
      status.textContent = s.connected ? `${s.cameraDevice.transport} · 已连接 · 刚刚更新（演示）` : '连接已断开 · 上次读取（演示）';
      status.classList.toggle('disconnected', !s.connected);
    }
    if (route === 'editor' || route === 'adjust') showTool(d, s.activeTool);
    updateEdits(d);
  };
  P.beforeNavigate = (d, route, b) => {
    if (route === 'camera-connect' && b.matches('.tab, .rail button, .side-row, .camera-source-nav button')) { navigate(d, route, { root: true }); return false; }
    if (route === 'editor' && b.matches('.photo-cell, .project-card, .album-row, .dash-thumb, [data-photo]')) {
      const image = $('img', b);
      const photo = image?.getAttribute('src') || `photos/${b.dataset.photo || 'portrait'}.jpg`;
      const name = $('strong', b)?.textContent.trim() || ({ 'photos/portrait.jpg': '花田', 'photos/street.jpg': '街拍', 'photos/landscape.jpg': '山湖' })[photo] || '示例照片';
      openPhoto(d, photo, name); return false;
    }
    return true;
  };

  const documentFields = ['photo', 'photoName', 'exposure', 'savedExposure', 'steps', 'step', 'savedSteps', 'savedStep', 'dirty', 'draft', 'params', 'pending', 'activeParam', 'activeTool'];
  devices.forEach(d => { state[d].documents = {}; });
  function openPhoto(d, photo, name) {
    navigate(d, 'editor', { replaceDocument: true, prepare: () => {
      const s = state[d];
      s.documents[s.photo] = structuredClone(Object.fromEntries(documentFields.map(key => [key, s[key]])));
      const params = { 曝光: 0, 对比度: 0, 高光: 0, 阴影: 0, 饱和度: 0, 色温: 0, 清晰度: 0, 降噪: 0, 滤镜: '原片', 裁剪: '原比例' };
      const fresh = { params, pending: null, activeParam: '曝光', activeTool: '调整', photo, photoName: name, exposure: 0, savedExposure: 0, steps: [{ name: '打开示例照片', exposure: 0, params }], step: 0, savedSteps: [{ name: '打开示例照片', exposure: 0, params }], savedStep: 0, dirty: false, draft: false };
      Object.assign(s, structuredClone(s.documents[photo] || fresh)); s.scenario = 'normal';
    } });
  }

  function saveDialog(d, exporting) {
    const s = state[d]; let failed = s.scenario === 'save-error';
    let fileName = `${s.photoName}${exporting ? '.jpg' : '.pcraft'}`;
    const show = () => {
      const layer = openModal(d, failed ? '保存失败 · 演示' : exporting ? '导出副本' : '保存项目', `<p>${failed ? '模拟原因：目标位置不可写。当前照片与调整仍保留，请重试或改存副本。' : exporting ? '导出保留原项目；格式、尺寸与目标位置在确认后统一执行。' : '项目保留图层与可编辑参数。当前仅演示确认流程。'}</p>
        <label class="dialog-field">名称<input value="${escape(fileName)}" aria-label="${exporting ? '导出' : '项目'}文件名"></label>
        ${exporting ? '<label class="dialog-field">格式<select><option>JPEG · 质量 90%</option><option>PNG</option></select></label><label class="dialog-field">尺寸<select><option>原尺寸</option><option>长边 2048</option></select></label>' : ''}
        <p class="prototype-note">演示不会写入文件，也不调用分享面板。</p><div class="dialog-actions"><button data-dialog-action="cancel">继续编辑</button>${!exporting ? '<button data-dialog-action="export">导出副本</button>' : ''}${!failed ? '<button data-dialog-action="fail">模拟保存失败</button>' : '<button data-dialog-action="copy">演示改存副本</button>'}<button class="primary" data-dialog-action="save">${failed ? '演示重试成功' : '确认演示'}</button></div>`, {
          cancel: closeModal,
          export: () => saveDialog(d, true),
          fail: () => { fileName = $('input', layer).value; failed = true; s.scenario = 'save-error'; render(d, 'root', false); show(); },
          copy: () => { const input = $('input', layer); if (!input.value.trim()) { input.setAttribute('aria-invalid', 'true'); toast('请填写文件名。'); input.focus(); return; } finish('已演示改存副本'); },
          save: () => {
            const input = $('input', layer);
            if (!input.value.trim()) { input.setAttribute('aria-invalid', 'true'); toast('请填写文件名。'); input.focus(); return; }
            finish(exporting ? '已演示导出确认' : '已演示保存确认');
          }
        });
    };
    function finish(message) {
      applyPending(d);
      if (!exporting) {
        s.dirty = false; s.draft = false; s.savedExposure = s.exposure; s.savedStep = s.step;
        s.savedSteps = s.steps.map(step => ({ ...step }));
      }
      s.scenario = 'normal'; closeModal(); render(d, 'root', false);
      toast(`${message}；未生成任何真实文件。`);
    }
    show();
  }

  function batchCount(d) {
    if (d === 'phone') return $$('.batch-row.selected', screen(d, 'batch')).length;
    const page = screen(d, current(d));
    return $$('.film.sel, .thumb.sel, .photo-cell.sel', page).length;
  }
  function updateSelection(d) {
    const n = batchCount(d); const page = screen(d, 'batch');
    if (page) {
      $$('.batch-count', page).forEach(el => { el.textContent = `已选 ${n} 张`; });
      const total = $$('.batch-row', page).length;
      $('.batch-summary span', page).textContent = `已选 ${n} / ${total} 张 · 示例照片`;
      $$('[data-action="select-all"]', page).forEach(b => { b.textContent = n === total ? '取消全选' : '全选'; });
      $$('[data-batch-action]', page).forEach(b => { b.disabled = n === 0; });
      $$('.batch-row', page).forEach(b => { b.setAttribute('aria-pressed', String(b.classList.contains('selected'))); });
    }
  }

  function batchDialog(d, name, fail = false) {
    let count = batchCount(d);
    if (!count) { toast('请先选择至少一张照片。'); return; }
    let timer; let completed = 0; let failed = false; let cancelled = false;
    const layer = openModal(d, `${name} · ${count} 张`, `<p>先确认参数和预览，再开始逐张处理。</p><label class="dialog-field">曝光<input data-batch-exposure type="range" min="-2" max="2" step="0.1" value="0.3" aria-label="批量曝光"><output>+0.3 EV</output></label>
      <label class="dialog-field">输出尺寸<select><option>保持原尺寸</option><option>长边 2048 · 等比缩小</option></select></label>
      <div class="batch-preview"><img src="${escape(state[d].photo)}" alt="首张照片的演示预览"><span>首张示例 · 参数预览</span></div>
      <label class="dialog-check"><input type="checkbox" data-batch-fail ${fail ? 'checked' : ''}>模拟一张照片处理失败</label>
      <p class="batch-progress-label" aria-live="polite">待开始 · ${count} 张</p><progress value="0" max="${count}" aria-label="演示批量进度"></progress>
      <p class="prototype-note">不处理真实照片、不生成文件；取消会在当前张结束后停止。</p>
      <div class="dialog-actions"><button data-dialog-action="close">返回选择</button><button data-dialog-action="cancel" hidden>取消处理</button><button data-dialog-action="retry" hidden>仅重试失败项</button><button class="primary" data-dialog-action="start">开始演示</button></div>`, {
        close: closeModal,
        cancel: () => { cancelled = true; $('[data-dialog-action="cancel"]', layer).disabled = true; label('正在结束当前张…'); },
        retry: () => { failed = false; $('[data-dialog-action="retry"]', layer).hidden = true; label('失败项重试中…'); timer = setTimeout(() => { label(`失败项重试完成 · 已处理的 ${completed} 张均演示成功${completed < count ? ` · 另有 ${count - completed} 张未处理` : ''} · 未生成文件`); state[d].scenario = 'normal'; $('[data-review-scenario]', $(`[data-review="${d}"]`)).value = 'normal'; }, 600); },
        start: () => {
          $('[data-dialog-action="start"]', layer).hidden = true; $('[data-dialog-action="cancel"]', layer).hidden = false;
          $('[data-dialog-action="close"]', layer).hidden = true;
          $$('input, select', layer).forEach(el => { el.disabled = true; });
          timer = setInterval(() => {
            completed += 1;
            if ($('[data-batch-fail]', layer).checked && completed === Math.min(2, count)) failed = true;
            $('progress', layer).value = completed; label(`已处理 ${completed} / ${count} 张 · 演示`);
            if (cancelled || completed === count) {
              clearInterval(timer); timer = null;
              $('[data-dialog-action="cancel"]', layer).hidden = true; $('[data-dialog-action="close"]', layer).hidden = false;
              $('[data-dialog-action="retry"]', layer).hidden = !failed;
              label(cancelled ? `已取消 · 已处理 ${completed} / ${count} 张${failed ? ' · 1 张失败' : ''} · 其余未处理` : failed ? `${count - 1} 张演示成功 · 1 张失败：目标位置不可写。可仅重试失败项。` : `${count} 张演示完成 · 未生成真实文件`);
            }
          }, 400);
        }
      }, { onEscape: () => {
        if (timer && completed < count) { cancelled = true; label('正在结束当前张，随后停止；结束后可关闭。'); }
        else closeModal();
      }, cleanup: () => { clearInterval(timer); clearTimeout(timer); } });
    function label(text) { $('.batch-progress-label', layer).textContent = text; }
    $('[data-batch-exposure]', layer).addEventListener('input', e => {
      $('output', layer).textContent = `${signed(e.target.value)} EV`;
      $('.batch-preview img', layer).style.filter = `brightness(${Math.pow(2, Number(e.target.value) * .5)})`;
    });
  }

  function importDialog(d) {
    openModal(d, '导入照片或项目', '<p>选择示例继续 review。真实 App 此处调用系统文件或照片选择器，并显示权限与读取进度。</p><div class="import-samples"><button data-dialog-action="portrait">花田人像</button><button data-dialog-action="street">街拍</button><button data-dialog-action="landscape">山湖</button></div><p class="prototype-note">只载入原型自带图片，不读取你的相册。</p>', Object.fromEntries(['portrait', 'street', 'landscape'].map((photo, i) => [photo, () => {
      closeModal(); openPhoto(d, `photos/${photo}.jpg`, ['花田', '街拍', '山湖'][i]);
    }])));
  }

  function renderDiscovery(d, page) {
    const s = state[d], connecting = s.scenario === 'connecting';
    const currentCard = $('.camera-current', page); currentCard.hidden = !s.connected;
    $('[data-connected-name]', page).textContent = s.cameraDevice.name;
    $('[data-connected-address]', page).textContent = `${s.cameraDevice.transport} · ${s.cameraDevice.address} · 已连接（演示）`;
    let count = 0;
    $$('[data-camera-transport]', page).forEach(card => {
      card.hidden = s.discoveryEmpty || (s.cameraFilter !== 'all' && card.dataset.cameraTransport !== s.cameraFilter);
      if (!card.hidden) count++;
      const b = $('button', card); b.disabled = connecting;
      b.textContent = s.connected && s.cameraDevice.id === card.dataset.cameraTransport ? '进入监看' : '连接';
    });
    $('.camera-discovery-empty', page).hidden = !s.discoveryEmpty;
    $('.camera-result-count', page).textContent = s.discoveryEmpty ? '未发现设备 · 演示' : `${count} 台示例设备`;
    $$('[data-action="camera-filter"]', page).forEach(b => { const active = b.dataset.transport === s.cameraFilter; b.classList.toggle('active', active); b.setAttribute('aria-pressed', String(active)); b.disabled = connecting; });
    $$('[data-action="camera-scan"], [data-action="camera-manual"], [data-action="camera-no-results"]', page).forEach(b => { b.disabled = connecting; });
  }

  function connectCamera(d, device) {
    const s = state[d];
    if (s.scenario === 'connecting') return;
    if (s.connected && s.cameraDevice.id === device.id) { navigate(d, P.cameraRoute(d), { index: true }); return; }
    const begin = () => {
      closeModal(); s.pendingCamera = { ...device }; s.connected = false; s.scenario = 'connecting'; s.permitted = true;
      navigate(d, 'camera-connect', { root: true }); render(d, 'root', false);
    };
    if (s.connected) openModal(d, '切换连接的相机？', `<p>将断开当前 ${escape(s.cameraDevice.name)}，再连接 ${escape(device.name)}。已取回的照片保留。</p><div class="dialog-actions"><button data-dialog-action="cancel">保留当前连接</button><button class="primary" data-dialog-action="switch">切换并连接</button></div>`, { cancel: closeModal, switch: begin });
    else begin();
  }
  P.connectCamera = connectCamera;

  function manualCamera(d) {
    const layer = openModal(d, '手动连接相机', '<p>输入相机地址；连接后进入监看。端口按机身连接设置填写。</p><label class="dialog-field">相机 IP 地址<input data-camera-address placeholder="192.168.5.42" inputmode="decimal" required aria-label="相机 IP 地址"></label><label class="dialog-field">端口<input data-camera-port type="number" min="1" max="65535" value="15740" required aria-label="相机端口"></label><p class="camera-address-error" role="alert" hidden>请输入有效的 IPv4 地址与 1–65535 的端口。</p><p class="prototype-note">这里只演示输入与连接状态，不发起网络连接。</p><div class="dialog-actions"><button data-dialog-action="cancel">取消</button><button class="primary" data-dialog-action="connect">连接</button></div>', { cancel: closeModal, connect: () => {
      const input = $('[data-camera-address]', layer), portInput = $('[data-camera-port]', layer);
      const address = input.value.trim(), octets = address.split('.'), port = Number(portInput.value);
      const validIP = octets.length === 4 && octets.every(v => /^\d{1,3}$/.test(v) && Number(v) <= 255);
      const validPort = portInput.value.trim() !== '' && Number.isInteger(port) && port >= 1 && port <= 65535;
      $('.camera-address-error', layer).hidden = validIP && validPort;
      input.setAttribute('aria-invalid', String(!validIP)); portInput.setAttribute('aria-invalid', String(!validPort));
      if (!validIP || !validPort) { (!validIP ? input : portInput).focus(); return; }
      closeModal(); connectCamera(d, { name: '手动连接相机', transport: 'Wi-Fi', address: `${address}:${port}`, id: `manual:${address}:${port}` });
    } });
  }

  const handlers = {
    history: openHistory,
    'apply-adjust': d => { if (applyPending(d)) toast('已应用本轮调整 · 合并为一条历史'); },
    'cancel-adjust': d => { cancelPending(d); toast('已取消本轮预览'); },
    save: d => saveDialog(d, false), export: d => saveDialog(d, true), import: importDialog,
    library: d => navigate(d, 'library', { root: true }),
    grant: d => { state[d].scenario = 'normal'; state[d].permitted = true; state[d].connected = true; render(d); toast('模拟授权完成；未请求系统权限。'); },
    'connect-ok': d => {
      const s = state[d];
      if (s.scenario !== 'connecting' || !s.pendingCamera) return;
      s.cameraDevice = s.pendingCamera; s.pendingCamera = null;
      s.scenario = 'normal'; s.connected = true; s.captures = 0;
      navigate(d, P.cameraRoute(d), { index: true });
      toast('模拟连接完成；没有连接真实相机。');
    },
    'connect-fail': d => { state[d].scenario = 'connect-error'; state[d].connected = false; render(d); toast('模拟连接失败：机身确认超时，可重试。'); },
    'connect-cancel': d => { state[d].scenario = 'normal'; state[d].connected = false; state[d].pendingCamera = null; navigate(d, 'camera-connect', { root: true }); render(d); },
    'camera-discover': d => navigate(d, 'camera-connect', { root: true }),
    'camera-resume': d => { if (state[d].connected) navigate(d, P.cameraRoute(d), { index: true }); },
    'camera-filter': (d, b) => { state[d].cameraFilter = b.dataset.transport; render(d, 'root', false); },
    'camera-no-results': d => { state[d].discoveryEmpty = true; render(d, 'root', false); },
    'camera-scan': d => { if (state[d].scenario === 'connecting') return; state[d].discoveryEmpty = false; state[d].scenario = 'normal'; render(d, 'root', false); toast('已重新载入示例设备列表；未扫描真实网络或 USB。'); },
    'camera-choose': (d, b) => connectCamera(d, { name: 'ZV-E10', transport: b.dataset.transport === 'usb' ? 'USB' : 'Wi-Fi', address: b.dataset.transport === 'usb' ? '设备 001' : '192.168.5.42', id: b.dataset.transport }),
    'camera-retry': d => connectCamera(d, state[d].pendingCamera || state[d].cameraDevice),
    'camera-manual': manualCamera,
    reconnect: d => connectCamera(d, state[d].cameraDevice), stream: d => { state[d].scenario = 'normal'; state[d].monitor = 'standard'; render(d); },
    'restore-model': d => { state[d].scenario = 'normal'; render(d); toast('模拟模型已就绪。'); },
    capture: d => { if ((!state[d].connected && current(d) !== 'camera-local') || !state[d].permitted) return; state[d].captures += 1; toast(`演示快门反馈 · 第 ${state[d].captures} 次；没有拍摄或存储照片。`); },
    focus: () => toast('演示 S1 对焦反馈；没有向机身发送指令。'),
    undo: d => moveHistory(d, -1), redo: d => moveHistory(d, 1),
    collapse: d => { if (d === 'phone') P.back(d); else { screen(d, current(d)).classList.toggle('dock-collapsed'); toast('再次点工具或调整可展开面板。'); } },
    'select-all': d => { const rows = $$('.batch-row', screen(d, 'batch')); const all = rows.every(r => r.classList.contains('selected')); rows.forEach(r => r.classList.toggle('selected', !all)); updateSelection(d); },
    disconnect: d => openModal(d, '断开外接相机？', '<p>断开后停止实时取景和远程拍摄，已取回的照片仍可查看和处理。</p><div class="dialog-actions"><button data-dialog-action="cancel">继续连接</button><button class="danger" data-dialog-action="disconnect">演示断开</button></div>', { cancel: closeModal, disconnect: () => { closeModal(); state[d].connected = false; state[d].scenario = 'disconnected'; render(d); toast('已演示断连；没有操作真实机身。'); } }),
    settings: d => openModal(d, '设置 · 演示', '<p>外观、文件位置与缓存设置的完整页面尚待定义。相机的连接与机身信息可从「相机」进入查看。</p><div class="dialog-actions"><button class="primary" data-dialog-action="done">完成</button></div>', { done: closeModal }),
    'device-info': d => openModal(d, '设备信息 · 演示', `<dl class="device-info-list"><dt>型号 / 厂商</dt><dd>${escape(state[d].cameraDevice.name)}（示例）</dd><dt>连接</dt><dd>${state[d].connected ? `${escape(state[d].cameraDevice.transport)} · 已连接（演示）` : '已断开 · 上次读取（演示）'}</dd><dt>序列号</dt><dd>机身未提供</dd><dt>电量 / 存储</dt><dd>暂不可读取</dd><dt>镜头 / 固件</dt><dd>暂不可读取</dd></dl><p>仅展示连接读到的字段。未提供的信息保持未知，不通过联网型号资料推算机身实时状态。切换设备请返回发现相机。</p><p class="prototype-note">此处为示例设备资料。字段来源与实现条件见页面外的「交互与落地规则」。</p><div class="dialog-actions"><button data-dialog-action="discover">查找其他相机</button><button data-dialog-action="disconnect" ${state[d].connected ? '' : 'disabled'}>断开相机</button><button class="primary" data-dialog-action="done">完成</button></div>`, { done: closeModal, discover: () => { closeModal(); navigate(d, 'camera-connect', { root: true }); }, disconnect: () => handlers.disconnect(d) }),
    look: (d, b) => { if (state[d].activeTool !== '滤镜') { applyPending(d); state[d].activeTool = '滤镜'; } beginPreview(d); state[d].params.滤镜 = b.textContent.trim(); b.parentElement.querySelectorAll('.f-look, .preset').forEach(el => { el.classList.toggle('on', el === b); el.setAttribute('aria-pressed', String(el === b)); }); normalizePreview(d); toast('滤镜预览中；应用或切换工具时记录一次。'); }
  };

  function moveHistory(d, delta) {
    const s = state[d];
    if (s.pending) { cancelPending(d); toast('已取消未应用的预览，保留已应用历史。'); return; }
    const next = s.step + delta;
    if (next < 0 || next >= s.steps.length) return;
    s.step = next; s.exposure = s.steps[next].exposure; s.params = structuredClone(s.steps[next].params); s.dirty = true; updateEdits(d);
    toast(`演示历史：${s.steps[next].name}`);
  }

  document.addEventListener('input', e => {
    if (!e.target.matches('[data-edit-param]')) return;
    const d = deviceOf(e.target), key = e.target.dataset.editParam;
    beginPreview(d); state[d].params[key] = Number(e.target.value);
    state[d].exposure = state[d].params.曝光; normalizePreview(d);
  });
  // Pointer release and change events never commit a preview transaction.

  document.addEventListener('click', e => {
    const b = e.target.closest('button, [role="button"]');
    if (!b || b.disabled || b.closest('.prototype-modal')) return;
    const d = deviceOf(b); if (!d) return;
    const route = routeOf(d, b); if (!route) return;
    if (b.hasAttribute('data-back') || b.hasAttribute(`data-goto-${d}`) || b.hasAttribute('data-connect')) return;
    if (b.dataset.action && handlers[b.dataset.action]) { handlers[b.dataset.action](d, b); return; }
    if (b.matches('[data-batch-action]')) { batchDialog(d, b.dataset.batchAction); return; }
    if (b.matches('.batch-row')) { b.classList.toggle('selected'); updateSelection(d); return; }
    if (b.matches('.film, .thumb') && camera(route)) { b.classList.toggle('sel'); b.setAttribute('aria-pressed', String(b.classList.contains('sel'))); updateSelection(d); const label = $('.pad-batchbar .sel, .desk-selectbar .sel-count', screen(d, route)); if (label) label.textContent = `已选 ${batchCount(d)} 张`; return; }
    if (b.matches('[data-history-index]')) { moveHistory(d, Number(b.dataset.historyIndex) - state[d].step); return; }
    if (b.matches('[data-monitor-mode], [data-monitor-toggle]')) {
      const page = screen(d, route); const mode = b.dataset.monitorMode || (state[d].monitor === 'off' ? 'standard' : 'off');
      applyMonitor(d, page, mode); toast(`演示监看：${{ standard: '标准', large: '大屏', off: '关闭' }[mode]}`); return;
    }
    if (b.matches('[data-planned]')) { toast(`${b.dataset.planned}：功能规划中，原型仅展示入口。`); return; }
    if (b.matches('[data-recipe-once], [data-recipe], [data-advice], .advice-card button, .ai-chip, .suggest-row')) {
      if (state[d].scenario === 'model') { toast('模型不可用，保留当前编辑。可继续普通参数调整。'); return; }
      if (editor(route)) { applyPending(d); commitEdit(d, '人像精修（演示）'); }
      toast('已演示操作反馈；未运行模型或写入机身。'); return;
    }
    if (b.matches('[data-compare]')) return;
    if (b.dataset.paramChoice) {
      state[d].activeParam = b.dataset.paramChoice;
      const panel = b.closest('.dock-panel');
      $$('.param-chips button', panel).forEach(el => el.classList.toggle('on', el === b));
      const input = $('.param-slider input', panel), label = $('.param-slider label', panel), output = $('.param-slider b', panel);
      const exposure = b.dataset.paramChoice === '曝光';
      input.dataset.editParam = b.dataset.paramChoice; input.min = exposure ? -2 : -100; input.max = exposure ? 2 : 100; input.step = exposure ? .1 : 1;
      if (exposure) input.dataset.demoExposure = ''; else delete input.dataset.demoExposure;
      input.setAttribute('aria-label', b.dataset.paramChoice); label.textContent = b.dataset.paramChoice; output.dataset.paramValue = b.dataset.paramChoice; updateEdits(d); return;
    }
    if (b.dataset.cropRatio) {
      beginPreview(d); state[d].params.裁剪 = b.dataset.cropRatio; normalizePreview(d);
      $$('[data-crop-ratio]', b.parentElement).forEach(el => el.classList.toggle('on', el === b)); return;
    }
    if (b.matches('.tool, .pad-tools button, .f-tool, [data-tool-name]')) {
      const text = b.dataset.toolName || b.textContent.trim() || b.getAttribute('aria-label');
      if (text === '历史') { openHistory(d); return; }
      if (state[d].activeTool !== text) applyPending(d);
      state[d].activeTool = text;
      const target = { '调整': d === 'phone' ? 'adjust' : 'editor', '滤镜': d === 'phone' ? 'filter' : 'editor', '选区': d === 'phone' ? 'selection' : 'editor' }[text];
      screen(d, route).classList.remove('dock-collapsed');
      if (target && target !== route) navigate(d, target);
      else showTool(d, text);
      return;
    }
    if (b.matches('.dock-tabs button')) { toast('本轮不同参数连续预览，统一应用时计入一条历史。'); return; }
    if (b.matches('.tab.active, .rail .active')) return;
    toast(`${b.textContent.trim() || b.getAttribute('aria-label') || '此操作'}：当前展示入口，完整行为待接入。`);
  });

  function showTool(d, name) {
    const page = screen(d, current(d));
    const dock = $('.editor-dock, .pad-dock, .desk-inspector', page);
    if (!dock) return;
    $('.tool-preview-panel', dock)?.remove();
    const content = $('.dock-panel, .dock-body, .insp-body', dock);
    if (content) content.hidden = name !== '调整';
    $$('.tool, .pad-tools button, .f-tool, [data-tool-name]', page).forEach(b => b.classList.toggle('active', (b.dataset.toolName || b.textContent.trim()) === name));
    if (name === '调整') return;
    const panel = document.createElement('div'); panel.className = 'tool-preview-panel';
    panel.innerHTML = `<strong>${escape(name)}</strong>${name === '裁剪' ? '<p>裁剪范围预览 · 原图保持可恢复</p><div class="crop-ratios">' + ['原比例', '1:1', '4:5'].map(r => `<button data-crop-ratio="${r}">${r}</button>`).join('') + '</div>' : '<p>此工具的详细控制待补充，可切回调整继续 review。</p>'}`;
    dock.prepend(panel); updateEdits(d);
  }
  document.addEventListener('keydown', e => {
    const target = e.target.closest?.('[role="button"]:not(button)');
    if (target && ['Enter', ' '].includes(e.key)) { e.preventDefault(); target.click(); }
  });

  $$('[data-compare]').forEach(b => {
    const host = b.closest('.editor-stage, .pad-canvas, .desk-canvas');
    if (!host) return;
    const off = () => { host.classList.remove('show-original'); b.classList.remove('holding'); b.setAttribute('aria-pressed', 'false'); };
    const on = e => { if (e) e.preventDefault(); host.classList.add('show-original'); b.classList.add('holding'); b.setAttribute('aria-pressed', 'true'); };
    b.addEventListener('pointerdown', on);
    ['pointerup', 'pointerleave', 'pointercancel', 'blur'].forEach(name => b.addEventListener(name, off));
    b.addEventListener('keydown', e => { if (e.key === ' ' || e.key === 'Enter') on(e); });
    b.addEventListener('keyup', off); window.addEventListener('blur', off);
  });

  const initial = Object.fromEntries(devices.map(d => [d, structuredClone(state[d])]));
  P.reset = d => {
    closeModal(); Object.assign(state[d], structuredClone(initial[d]), { trail: d === 'phone' ? ['library'] : ['library', 'editor'], scenario: 'normal' });
    $$('.tool-preview-panel', viewport(d)).forEach(panel => panel.remove());
    $$('.dock-panel, .dock-body, .insp-body', viewport(d)).forEach(panel => { panel.hidden = false; });
    $$('.batch-row', screen('phone', 'batch')).forEach((b, i) => { if (d === 'phone') b.classList.toggle('selected', i < 6); });
    $$('[data-review-size]', $(`[data-review="${d}"]`)).forEach(el => { el.value = state[d].size; });
    $$('[data-review-platform]', $(`[data-review="${d}"]`)).forEach(el => { el.value = state[d].platform; });
    P.platform(d);
    $$('[data-' + d + '-screen]', viewport(d)).forEach(page => page.classList.remove('dock-collapsed'));
    P.resize(d, state[d].size); render(d); P.writeURL(true); updateSelection(d); toast('本设备演示已重置。');
  };
  devices.forEach(d => { render(d, 'root', false); updateSelection(d); });
  const requestedHistory = devices.find(d => state[d].initialHistory);
  if (requestedHistory) openHistory(requestedHistory);
  const hash = location.hash.slice(1);
  if (devices.includes(hash)) document.getElementById(hash).scrollIntoView?.();
})();
