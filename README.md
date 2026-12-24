# Biscuit website

The website is made up of two parts: the main website (<https://biscuitsec.org>)
and the documentation website (<https://doc.biscuitsec.org>). Both sites
require a JS bundle for editor components to work correctly.

## Required tools

The website requires the following tools:

- `npm` for bundling frontend assets
- `zola` for building the main website
- `pagefind` for building the search index (`npx pagefind` works too)
- `mdbook` for building the documentation website

`zola` and `mdbook` can be downloaded from the release pages:

- <https://github.com/getzola/zola/releases>
- <https://github.com/rust-lang/mdBook/releases>

`npm` can be installed through your operating system tooling or via `nvm`.

## Frontend build 

- go to the `wc/` directory
- `npm install`
- `npm run build`

## Preview the main website output

- make sure you've built the frontend bundle
- run `zola serve`
- point your browser to the URL displayed in the console output

`zola serve` does not build the search index. To try search, run
`zola build && pagefind --site public --serve`.

Running `zola build` and opening generated files directly in your browser won't
work as the datalog component files require being served over HTTP.

## Preview the documentation output

- make sure you've built the frontend bundle
- go to the `docs/` directory
- run `mdbook serve`
- point your browser to the URL displayed in the console output

Running `mdbook serve` and opening generated files directly in your browser won't
work as the datalog component files require being served over HTTP.

## Social media preview image

`static/img/social.png` is rendered from `social-card.html`:

```
chromium --headless --hide-scrollbars --window-size=1200,630 --screenshot=static/img/social.png "file://$PWD/social-card.html"
```
