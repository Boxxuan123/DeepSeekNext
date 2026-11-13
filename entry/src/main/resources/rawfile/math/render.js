'use strict';
(() => {
  let chain = Promise.resolve();
  function send(packet) {
    if (window.MathRenderBridge && typeof window.MathRenderBridge.receive === 'function') {
      window.MathRenderBridge.receive(JSON.stringify(packet));
    }
    return packet;
  }
  async function render(options) {
    const result = { id: String(options.id || ''), svg: '', widthEm: 0, heightEm: 0, error: true };
    try {
      if (typeof options.latex !== 'string' || options.latex.length > 6000 || !result.id) return send(result);
      await window.MathJax.startup.promise;
      // Keep equation counters local to this expression; macro definitions and
      // dynamically loaded TeX extensions are disabled by the configuration.
      window.MathJax.texReset();
      const container = await window.MathJax.tex2svgPromise(options.latex, {
        display: options.display === true, em: 16, ex: 8, containerWidth: 100000
      });
      const svg = container.querySelector('svg');
      if (!svg || svg.querySelector('[data-mml-node="merror"]')) return send(result);
      const viewBox = (svg.getAttribute('viewBox') || '').trim().split(/\s+/).map(Number);
      if (viewBox.length !== 4 || !viewBox.every(Number.isFinite)) return send(result);
      // The bundled TeX SVG font uses 1000 path units per em. Its ex attributes
      // use the font's 0.442em x-height, so treating an ex as 0.5em enlarges both
      // native dimensions and makes inline formulas wrap before normal text.
      const widthEm = viewBox[2] / 1000;
      const heightEm = viewBox[3] / 1000;
      if (![widthEm, heightEm].every((number) => Number.isFinite(number) && number > 0 && number < 500)) {
        return send(result);
      }
      // Standalone paths work in native SVG decoders without web fonts or <use>.
      svg.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
      svg.setAttribute('width', String(widthEm * 20));
      svg.setAttribute('height', String(heightEm * 20));
      svg.removeAttribute('style');
      svg.querySelectorAll('[fill="currentColor"]').forEach((node) => node.setAttribute('fill', '#EDEDED'));
      svg.querySelectorAll('[stroke="currentColor"]').forEach((node) => node.setAttribute('stroke', '#EDEDED'));
      svg.setAttribute('color', '#EDEDED');
      const source = new XMLSerializer().serializeToString(svg);
      if (source.length > 262144 || /<(?:script|image|foreignObject|a)(?:\s|>)/i.test(source) ||
          /(?:href|onload|onerror)\s*=/i.test(source)) return send(result);
      return send({ id: result.id, svg: source, widthEm, heightEm, error: false });
    } catch (_) {
      return send(result);
    }
  }
  window.renderMath = function(options) {
    const pending = chain.then(() => render(options));
    chain = pending.catch(() => {});
    return pending;
  };
})();
