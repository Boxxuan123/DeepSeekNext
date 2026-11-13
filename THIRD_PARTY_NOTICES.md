# Third-party resources

## MathJax 3.2.2

The application bundles the unmodified `es5/tex-svg.js` distribution from [MathJax 3.2.2](https://github.com/mathjax/MathJax/tree/3.2.2), licensed under Apache License 2.0.

- Distribution: `entry/src/main/resources/rawfile/math/tex-svg.js`
- License: `entry/src/main/resources/rawfile/math/LICENSE`
- SHA-256: `d4295dc33744836935c1399feece5159577b34c5c8ffb9f1c6324cd82e03a882`

The local configuration enables the base and AMS TeX packages and SVG output. No CDN is used at runtime. The application's `config.js` and `render.js` are separate from the bundled distribution.
