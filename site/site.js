  // Suggest the page in the visitor's language (no automatic redirect).
  (() => {
    const pages = { zh: '/', en: '/en/', ja: '/ja/' };
    const here = document.documentElement.lang.slice(0, 2);
    const pref = (navigator.languages || [navigator.language]).map(l => l.slice(0, 2).toLowerCase()).find(l => pages[l]) || 'en';
    const bar = document.querySelector('.langbar');
    if (!bar || pref === here) return;
    try { if (localStorage.getItem('zl-langbar') === 'off') return; } catch (e) {}
    const text = { zh: '查看中文版', en: 'View this page in English', ja: '日本語で見る' };
    const link = bar.querySelector('a');
    link.href = pages[pref]; link.lang = pref; link.textContent = text[pref] + ' →';
    bar.classList.add('show');
    bar.querySelector('button').addEventListener('click', () => {
      bar.classList.remove('show');
      try { localStorage.setItem('zl-langbar', 'off'); } catch (e) {}
    });
    document.querySelectorAll('nav .langs a').forEach(a => a.addEventListener('click', () => {
      try { localStorage.setItem('zl-langbar', 'off'); } catch (e) {}
    }));
  })();
  // The download starts as usual; the thank-you box opens on top a moment later.
  const thanks = document.getElementById('thanks');
  document.querySelectorAll('a.dl').forEach(a => a.addEventListener('click', () => {
    setTimeout(() => { if (!thanks.open) thanks.showModal(); }, 400);
  }));
  thanks.querySelector('.close').addEventListener('click', () => thanks.close());
  thanks.addEventListener('click', e => {   // a click on the dimmed backdrop closes it
    const r = thanks.getBoundingClientRect();
    if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) thanks.close();
  });
