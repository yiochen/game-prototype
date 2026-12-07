import spec from '../../../godot/content/ui_playground.json';
const ART = import.meta.glob('../{bubbles,currency}/*.png', { eager: true, query: '?url', import: 'default' });
const art = path => ART[`../${path}.png`];
const glyph = (name, s) => `<span class="ui-glyph g-${name}"${s ? ` style="--s:${s}px"` : ''}></span>`;

function widget(cell) {
  const p = cell.props;
  switch (cell.widget) {
    case 'hud': {
      const tag = p.status ? 'div' : 'button';
      const cls = ['ui-hud', p.icon_only && 'icon', p.dot && 'dot', p.pressed && 'is-pressed'].filter(Boolean).join(' ');
      const inner = (p.icon ? `<img src="${art(p.icon)}" alt="">` : '') + (p.glyph ? glyph(p.glyph) : '') + (p.text && !p.icon_only ? `<span>${p.text}</span>` : '')
        + (p.count ? `<span class="ui-count">${p.count}</span>` : '');
      return `<${tag} class="${cls}" style="--h:44px">${inner}</${tag}>`;
    }
    case 'button': {
      const cls = ['ui-btn', p.tone, p.selected && 'selected', p.dot && 'dot', p.pressed && 'is-pressed'].filter(Boolean).join(' ');
      const inner = (p.glyph ? glyph(p.glyph) : '') + (p.text && !p.cost ? p.text : '') + (p.cost ? `<img src="${art(p.cost_icon)}" alt="">${p.cost}` : '');
      return `<button class="${cls}" style="width:${p.bw}px"${p.disabled ? ' aria-disabled="true"' : ''}>${inner}</button>`;
    }
    case 'dot': return `<span class="ui-dot"></span>`;
    case 'count': return `<span class="ui-count" style="position:static">${p.value}</span>`;
    case 'panel': return `<div class="ui-panel" style="width:${p.bw}px;height:${p.bh}px;box-sizing:border-box"></div>`;
    case 'sheet': return `<div class="ui-sheet" style="width:${p.bw}px;height:${p.bh}px;box-sizing:border-box"></div>`;
    case 'catalog': return `<div class="ui-catalog" style="width:${p.bw}px;height:${p.bh}px;box-sizing:border-box"></div>`;
    case 'close': return `<button class="ui-close${p.pressed ? ' is-pressed' : ''}" aria-label="Close"></button>`;
    case 'chip': {
      const lead = p.icon ? `<img src="${art(p.icon)}" alt="">` : p.glyph ? glyph(p.glyph) : p.port ? `<span class="ui-port ${p.port}"></span>` : '';
      return `<span class="ui-chip${p.tone ? ' ' + p.tone : ''}">${lead}${p.text}</span>`;
    }
    case 'bar': return `<div class="ui-bar ${p.kind}" style="width:${p.bw}px"><i style="width:${p.value * 100}%"></i></div>`;
    case 'tip': return `<span class="ui-tip${p.warn ? ' warn' : ''}${p.below ? ' below' : ''}">${p.text}</span>`;
    case 'bubble': return `<button class="ui-bubble${p.alert ? ' alert' : ''}${p.pressed ? ' is-pressed' : ''}" aria-label="${p.name}"><span class="face"><img src="${art(p.art)}" alt=""></span></button>`;
    case 'glyphs': return `<div style="position:relative;color:var(--ui-walnut)">${p.names.map((n, i) =>
      `<span style="position:absolute;left:${(i % 8) * 40 + 6}px;top:${Math.floor(i / 8) * 40 + 6}px">${glyph(n, 28)}</span>`).join('')}</div>`;
    case 'art': return `<div style="position:relative">${p.paths.map((path, i) =>
      `<img src="${art(path)}" alt="" style="position:absolute;left:${i * 48 + 4}px;top:4px;width:40px;height:40px;object-fit:contain">`).join('')}</div>`;
  }
  return '';
}

// Each playground demo, then its extra states (`compare`): props merged, null deletes a key.
const cells = spec.cells.flatMap(cell => [cell, ...(cell.compare || []).map(extra => {
  const props = { ...cell.props, ...extra.props };
  for (const key of Object.keys(props)) if (props[key] === null) delete props[key];
  return { ...cell, ...extra, props };
})]);
let y = 0, width = 0;
document.getElementById('board').innerHTML = cells.map(cell => {
  const html = `<div class="cell" data-id="${cell.id}" style="top:${y}px;width:${cell.w}px;height:${cell.h}px;background:${spec.backgrounds[cell.bg]}">`
    + `<div class="w" style="left:${cell.x}px;top:${cell.y}px">${widget(cell)}</div></div>`;
  y += cell.h; width = Math.max(width, cell.w);
  return html;
}).join('');
Object.assign(document.getElementById('board').style, { width: `${width}px`, height: `${y}px` });
document.body.dataset.ready = 'true';
