(function () {
  'use strict';

  const toast = document.getElementById('toast');
  let toastTimer = null;

  function showToast(text) {
    toast.textContent = text;
    toast.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toast.classList.remove('show'), 2200);
  }

  function activate(device, screen) {
    const attr = `data-${device}-screen`;
    document.querySelectorAll(`[${attr}]`).forEach((el) => {
      el.classList.toggle('active', el.getAttribute(attr) === screen);
    });
    const switcher = document.querySelector(`[data-switch="${device}"]`);
    if (switcher) {
      switcher.querySelectorAll('[data-screen]').forEach((btn) => {
        btn.classList.toggle('active', btn.getAttribute('data-screen') === screen);
      });
    }
  }

  document.querySelectorAll('[data-switch]').forEach((switcher) => {
    const device = switcher.getAttribute('data-switch');
    switcher.addEventListener('click', (event) => {
      const button = event.target.closest('[data-screen]');
      if (!button) return;
      activate(device, button.getAttribute('data-screen'));
    });
  });

  document.querySelectorAll('[data-goto-phone]').forEach((button) => {
    button.addEventListener('click', () => activate('phone', button.getAttribute('data-goto-phone')));
  });
  document.querySelectorAll('[data-goto-pad]').forEach((button) => {
    button.addEventListener('click', () => activate('pad', button.getAttribute('data-goto-pad')));
  });
  document.querySelectorAll('[data-goto-desktop]').forEach((button) => {
    button.addEventListener('click', () => activate('desktop', button.getAttribute('data-goto-desktop')));
  });

  const params = new URLSearchParams(location.search);
  ['phone', 'pad', 'desktop'].forEach((device) => {
    const screen = params.get(device);
    if (screen) activate(device, screen);
  });

  if (location.hash) {
    const target = document.querySelector(location.hash);
    if (target) setTimeout(() => window.scrollTo(0, target.getBoundingClientRect().top + window.scrollY), 10);
  }

  const recipeNames = {    '人像精修': '人像精修：肤色蒙版 → 磨皮 → 眼睛提亮',
    '去路人': '去路人：检测背景人物 → 修复 → 写入图层组',
    '换天空': '换天空：天空蒙版 → 替换 → 匹配色温',
    '证件照': '证件照：抠人 → 白底 → 证件裁剪',
    '批量套用': '批量套用：同组照片套用当前配方',
    '人物抠图': '人物抠图：生成蒙版 / 选区'
  };

  const batchNames = {
    '批量调整': '批量调整：白平衡 / 尺寸 / 色调 / 曝光补偿，可继续微调',
    '批量导出': '批量导出：对已选照片统一输出尺寸与格式',
    '套用配方': '套用配方：可包含通用参数，也可包含按图执行的局部操作'
  };

  function runRecipe(card) {
    const title = card.querySelector('strong');
    const run = card.querySelector('.run');
    const name = title ? title.textContent.trim() : '配方';
    if (run && run.classList.contains('running')) return;
    if (run) {
      run.classList.add('running');
      run.textContent = '运行中…';
    }
    showToast(`${name}：正在检测…`);
    setTimeout(() => {
      if (run) {
        run.classList.remove('running');
        run.classList.add('done');
        run.textContent = '已应用 · 可撤销';
      }
      showToast(recipeNames[name] || `${name}：已写入图层组，可撤销`);
    }, 900);
  }

  document.querySelectorAll('.recipe-card[data-recipe]').forEach((card) => {
    card.addEventListener('click', () => runRecipe(card));
  });
  document.querySelectorAll('.quick-chip[data-recipe]').forEach((chip) => {
    chip.addEventListener('click', () => {
      showToast(`${chip.textContent.trim()}：已运行，结果写入图层组`);
    });
  });

  document.querySelectorAll('[data-monitor-toggle]').forEach((button) => {
    button.addEventListener('click', () => {
      const screen = button.closest('[data-phone-screen], [data-pad-screen], [data-desktop-screen]');
      if (!screen) return;
      const panel = screen.querySelector('[data-panel-monitor]');
      const off = screen.querySelector('[data-monitor-off]');
      if (!panel || !off) return;
      panel.hidden = !panel.hidden;
      off.hidden = !panel.hidden;
      const sw = screen.querySelector('.switch');
      if (sw) sw.classList.toggle('on', !panel.hidden);
    });
  });

  document.querySelectorAll('[data-compare]').forEach((button) => {
    const host = button.closest('.editor-stage, .pad-canvas, .desk-canvas');
    if (!host) return;
    const on = (event) => {
      if (event) event.preventDefault();
      host.classList.add('show-original');
      button.classList.add('holding');
    };
    const off = () => {
      host.classList.remove('show-original');
      button.classList.remove('holding');
    };
    button.addEventListener('pointerdown', on);
    ['pointerup', 'pointerleave', 'pointercancel'].forEach((name) => button.addEventListener(name, off));
    button.addEventListener('keydown', (event) => { if (event.key === ' ' || event.key === 'Enter') on(event); });
    button.addEventListener('keyup', off);
  });

  document.querySelectorAll('.hist-item').forEach((item) => {
    item.addEventListener('click', () => {
      const list = item.parentElement;
      const items = [...list.children];
      const index = items.indexOf(item);
      items.forEach((row, rowIndex) => {
        row.classList.toggle('current', rowIndex === index);
        row.classList.toggle('future', rowIndex > index);
        const oldFlag = row.querySelector('.hist-flag');
        if (oldFlag) oldFlag.remove();
        if (rowIndex === index) {
          const flag = document.createElement('span');
          flag.className = 'hist-flag';
          flag.textContent = '当前';
          row.appendChild(flag);
        } else if (rowIndex > index) {
          const flag = document.createElement('span');
          flag.className = 'hist-flag';
          flag.textContent = '前进';
          row.appendChild(flag);
        }
      });
      showToast(`已跳到 ${item.querySelector('strong').textContent}`);
    });
  });

  const batchScreen = document.querySelector('[data-phone-screen="batch"]');
  function updateBatchSelection() {
    if (!batchScreen) return;
    const selected = [...batchScreen.querySelectorAll('.batch-row.selected')];
    const totalMB = selected.reduce((sum, row) => sum + Number.parseFloat(row.querySelector('.batch-meta').textContent), 0);
    batchScreen.querySelectorAll('.batch-count').forEach((el) => { el.textContent = `已选 ${selected.length} 张`; });
    batchScreen.querySelector('.batch-summary span').textContent = `已选 ${selected.length} 张 · ${totalMB.toFixed(1)} MB`;
    batchScreen.querySelectorAll('.batch-row').forEach((row) => { row.setAttribute('aria-pressed', String(row.classList.contains('selected'))); });
    batchScreen.querySelectorAll('[data-batch-action]').forEach((button) => { button.disabled = selected.length === 0; });
  }
  batchScreen?.querySelectorAll('.batch-row').forEach((row) => {
    row.addEventListener('click', () => {
      row.classList.toggle('selected');
      updateBatchSelection();
    });
  });
  batchScreen?.querySelector('.batch-summary button').addEventListener('click', () => {
    batchScreen.querySelectorAll('.batch-row').forEach((row) => { row.classList.add('selected'); });
    updateBatchSelection();
  });
  updateBatchSelection();

  document.querySelectorAll('[data-recipe-once]').forEach((button) => {
    button.addEventListener('click', () => {
      if (button.dataset.done) return;
      const name = button.getAttribute('data-recipe-once');
      const old = button.textContent;
      button.dataset.done = '1';
      button.textContent = '已运行';
      showToast(`${name}：检测完成，结果写入图层组，可撤销`);
      setTimeout(() => { button.textContent = old; delete button.dataset.done; }, 1800);
    });
  });

  document.querySelectorAll('[data-batch-action]').forEach((button) => {
    button.addEventListener('click', () => {
      const name = button.getAttribute('data-batch-action');
      showToast(batchNames[name] || `${name}：对当前选择执行批量操作`);
    });
  });

  document.querySelectorAll('[data-planned]').forEach((button) => {
    button.addEventListener('click', () => showToast(`${button.getAttribute('data-planned')}：需要新的端侧模型，当前未接入`));
  });

  document.querySelectorAll('[data-advice]').forEach((button) => {
    button.addEventListener('click', () => {
      button.textContent = '已应用';
      button.disabled = true;
      showToast('已写入机身：曝光补偿 −0.3 EV');
    });
  });

  document.querySelectorAll('.advice-card button').forEach((button) => {
    button.addEventListener('click', () => {
      button.textContent = '已应用';
      button.disabled = true;
      showToast('已写入机身：曝光补偿 −0.3 EV');
    });
  });

  document.querySelectorAll('.connect-row .go').forEach((button) => {
    if (button.hasAttribute('data-goto-phone')) return;
    button.addEventListener('click', () => showToast('USB 连接需要先在手机授权相机控制'));
  });
})();
