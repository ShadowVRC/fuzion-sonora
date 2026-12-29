// Connects the setup design (arcos-setup.html, unchanged) to the real system.
(() => {
  const call = m => window.webkit.messageHandlers.arcos.postMessage(JSON.stringify(m))
    .then(r => { const d = JSON.parse(r); if (d.error) throw new Error(d.error); return d; });

  system.scanNetworks = () => call({cmd: 'scan'}).then(d => { NETWORKS.splice(0, NETWORKS.length, ...d.networks); return NETWORKS; });
  system.joinNetwork = (ssid, password) => call({cmd: 'join', ssid, password: password || ''}).catch(err => {
    joining = null; paintNetworks(); netStatus(); refreshFooter();
    document.querySelector('#net-status').textContent = err.message;
    return new Promise(() => {});          // stay on this screen until the person tries again
  });
  system.applyTask = (id, payload) => call({cmd: id, payload, password: id === 'user' ? state.account.password : ''});

  // Choosing a layout switches the real keyboard, so the test box and password use it
  const choose = selectLayout;
  selectLayout = id => { choose(id); const l = currentLayout(); call({cmd: 'preview', layout: l.xkb[0], variant: l.xkb[1]}).catch(() => {}); };

  // "Start Using ArcOS": fade to black, then the desktop fades in over it
  document.querySelector('#start').onclick = () => {
    const black = document.createElement('div');
    black.style.cssText = 'position:fixed;inset:0;background:#000;opacity:0;z-index:999;transition:opacity .7s ease';
    document.body.append(black);
    requestAnimationFrame(() => requestAnimationFrame(() => black.style.opacity = 1));
    setTimeout(() => call({cmd: 'finish', payload: setupPayload()}).catch(() => black.remove()), 800);
  };
})();
