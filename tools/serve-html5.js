#!/usr/bin/env node
/**
 * 本地静态服务，跑 Frozen Engine 的 HTML5 构建。零依赖。
 *
 * 为什么不用 `python -m http.server` / `npx serve`：
 *   1. Windows 上 .js 常被注册表映射成 text/plain，严格 MIME 的浏览器会拒绝执行；
 *   2. 流式音频（Howler 的 html5 模式 / <audio>）靠 Range 拖进度，很多简易服务器不支持；
 *   3. 重建后必须拿到新的 9MB JS，不能让浏览器吃缓存。
 * 这里自带 MIME 覆盖 + Range + no-store。
 *
 * 用法：
 *   node tools/serve-html5.js                # 起服务并自动打开浏览器
 *   node tools/serve-html5.js --port 9000
 *   node tools/serve-html5.js --no-browser
 *   node tools/serve-html5.js --dir <目录>
 */

const http = require('http');
const fs = require('fs');
const path = require('path');
const { exec } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const CANDIDATES = [
  path.join(ROOT, 'export', 'release', 'html5', 'bin'),
  path.join(ROOT, 'export', 'debug', 'html5', 'bin'),
];

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ogg': 'audio/ogg',
  '.mp3': 'audio/mpeg',
  '.wav': 'audio/wav',
  '.mp4': 'video/mp4',
  '.xml': 'text/xml; charset=utf-8',
  '.txt': 'text/plain; charset=utf-8',
  '.atlas': 'text/plain; charset=utf-8',
};

function parseArgs(argv) {
  const out = { port: 8123, host: '127.0.0.1', dir: null, browser: true, verbose: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--port') out.port = parseInt(argv[++i], 10);
    else if (a === '--host') out.host = argv[++i];
    else if (a === '--dir') out.dir = argv[++i];
    else if (a === '--no-browser') out.browser = false;
    else if (a === '--verbose') out.verbose = true;
    else if (a === '-h' || a === '--help') out.help = true;
  }
  return out;
}

function pickRoot(explicit) {
  if (explicit) return path.resolve(explicit);
  for (const d of CANDIDATES) {
    if (fs.existsSync(path.join(d, 'index.html'))) return d;
  }
  return CANDIDATES[0];
}

function openBrowser(url) {
  const cmd = process.platform === 'win32' ? `start "" "${url}"`
    : process.platform === 'darwin' ? `open "${url}"`
    : `xdg-open "${url}"`;
  exec(cmd, (err) => { if (err) console.error('打开浏览器失败，请手动访问：' + url); });
}

function makeHandler(root, verbose) {
  return function (req, res) {
    try {
      handle(req, res, root, verbose);
    } catch (e) {
      // 单个请求出错不能带走整个服务
      console.error('[500] ' + (e && e.message ? e.message : e));
      try { res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' }); res.end('Internal Server Error'); } catch (_) {}
    }
  };
}

function handle(req, res, root, verbose) {
  const started = Date.now();
    const urlPath = decodeURIComponent((req.url || '/').split('?')[0].split('#')[0]);

    const finish = (code, extra) => {
      if (verbose || code >= 400) {
        console.log(`[${code}] ${req.method} ${urlPath}${extra ? ' ' + extra : ''} (${Date.now() - started}ms)`);
      }
    };

    if (req.method !== 'GET' && req.method !== 'HEAD') {
      res.writeHead(405, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Method Not Allowed');
      return finish(405);
    }

    // 目录穿越防护：解析后必须仍在 root 里
    let filePath = path.join(root, path.normalize(urlPath).replace(/^([/\\])+/, ''));
    if (!path.resolve(filePath).startsWith(path.resolve(root))) {
      res.writeHead(403, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Forbidden');
      return finish(403);
    }

    fs.stat(filePath, (err, st) => {
      if (!err && st.isDirectory()) {
        filePath = path.join(filePath, 'index.html');
        try { st = fs.statSync(filePath); } catch (e) { err = e; }
      }
      if (err || !st.isFile()) {
        res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end('Not found: ' + urlPath);
        return finish(404);
      }

      const type = MIME[path.extname(filePath).toLowerCase()] || 'application/octet-stream';
      const size = st.size;
      const headers = {
        'Content-Type': type,
        'Cache-Control': 'no-store, must-revalidate',
        'Accept-Ranges': 'bytes',
        'Last-Modified': st.mtime.toUTCString(),
      };

      // 空文件（例如 assets/fonts/fonts-go-here.txt 这种占位符）不能走 createReadStream，
      // end = size - 1 = -1 会直接抛 ERR_OUT_OF_RANGE 把进程带走。
      if (size === 0) {
        headers['Content-Length'] = '0';
        res.writeHead(200, headers);
        res.end();
        return finish(200);
      }

      // Range：流式音频拖进度靠它
      const range = req.headers.range;
      let start = 0;
      let end = size - 1;
      let code = 200;
      if (range) {
        const m = /^bytes=(\d*)-(\d*)$/.exec(range.trim());
        if (m && !(m[1] === '' && m[2] === '')) {
          if (m[1] === '') {
            const len = Math.min(parseInt(m[2], 10), size);
            start = size - len;
          } else {
            start = parseInt(m[1], 10);
            end = m[2] === '' ? size - 1 : parseInt(m[2], 10);
          }
          if (start >= size) {
            res.writeHead(416, { 'Content-Range': `bytes */${size}` });
            res.end();
            return finish(416);
          }
          end = Math.min(end, size - 1);
          code = 206;
          headers['Content-Range'] = `bytes ${start}-${end}/${size}`;
        }
      }

      headers['Content-Length'] = String(end - start + 1);
      res.writeHead(code, headers);
      if (req.method === 'HEAD') {
        res.end();
        return finish(code);
      }
      const stream = fs.createReadStream(filePath, { start, end });
      stream.on('error', () => { res.destroy(); finish(500); });
      stream.on('end', () => finish(code));
      stream.pipe(res);
    });
}

function listen(server, host, port, tries) {
  return new Promise((resolve, reject) => {
    const onError = (e) => {
      server.removeListener('listening', onListening);
      if (e.code === 'EADDRINUSE' && tries > 0) {
        resolve(listen(server, host, port + 1, tries - 1));
      } else {
        reject(e);
      }
    };
    const onListening = () => {
      server.removeListener('error', onError);
      resolve(port);
    };
    server.once('error', onError);
    server.once('listening', onListening);
    server.listen(port, host);
  });
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log(fs.readFileSync(__filename, 'utf8').split('*/')[0]);
    return 0;
  }

  const root = pickRoot(args.dir);
  const index = path.join(root, 'index.html');
  if (!fs.existsSync(index)) {
    console.error('找不到 ' + index);
    console.error('先构建：haxelib run lime build html5 -release');
    return 1;
  }
  if (!fs.existsSync(path.join(root, 'FrozenEngine.js'))) {
    console.error('目录里没有 FrozenEngine.js —— 这个构建可能被 -D no-compilation 跳过编译了。');
    console.error('删掉 export/release/html5/haxe/*.hxml 后重新 lime build html5。');
    return 1;
  }

  const server = http.createServer(makeHandler(root, args.verbose));
  server.keepAliveTimeout = 5000;
  const port = await listen(server, args.host, args.port, 50);
  const url = `http://${args.host}:${port}/index.html`;

  console.log('目录 : ' + root);
  console.log('地址 : ' + url);
  console.log('停止 : Ctrl+C');
  if (args.browser) setTimeout(() => openBrowser(url), 300);

  process.on('SIGINT', () => {
    console.log('\n已停止');
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 500);
  });
  return null;
}

main().then((code) => { if (code !== null) process.exit(code); })
  .catch((e) => { console.error(e && e.message ? e.message : e); process.exit(1); });
