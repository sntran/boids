// The module node:net for the runtime of BEAM.com in this test (the alias
// of wrangler.jsonc). The runtime uses only net.connect() of node:net, for
// the outgoing TCP connections of the VM (wasm_tcp). Workers cannot open a
// TCP connection to another Worker, so this module connects to the address
// 10.0.0.K with a WebSocket to /.tcp/PORT of the Durable Object of the node
// nK (nodes.js): the runtime of that object gives the WebSocket to its
// listener on PORT. Another address gets an error.
import { env } from 'cloudflare:workers';
import { EventEmitter } from 'node:events';
import { toNode } from './nodes.js';

// The messages and the bytes of the connections of this isolate, in the
// log each 10 s while they change: the cost of the distribution.
const counts = { out: 0, outBytes: 0, in: 0, inBytes: 0 };
let logging = false;

function count(direction, bytes) {
  counts[direction] += 1;
  counts[direction + 'Bytes'] += bytes.length;
  if (logging) return;
  logging = true;
  let last = 0;
  const timer = setInterval(() => {
    const total = counts.out + counts.in;
    if (total === last) { clearInterval(timer); logging = false; return; }
    last = total;
    console.log(`net.js: ${counts.out} messages out (${counts.outBytes} bytes), ${counts.in} in (${counts.inBytes} bytes)`);
  }, 10000);
}

class Socket extends EventEmitter {
  constructor() {
    super();
    this.ws = null;
    this.waiting = [];  // the data that came before a 'data' listener
    this.closed = false;
  }

  on(event, listener) {
    super.on(event, listener);
    if (event === 'data') for (const b of this.waiting.splice(0)) this.emit('data', b);
    return this;
  }

  write(bytes, done) {
    count('out', bytes);
    try { this.ws.send(bytes); } catch (e) { this.fail(e); }
    done?.();
    return true;
  }

  end(done) {
    this.close();
    done?.();
  }

  destroy() {
    this.close();
  }

  // A WebSocket has no flow control: the runtime keeps the bytes that
  // the VM did not read (Inbound of worker.js).
  pause() {}
  resume() {}

  close() {
    if (this.closed) return;
    this.closed = true;
    try { this.ws?.close(1000); } catch {}
    this.emit('close');
  }

  fail(error) {
    if (this.listenerCount('error')) this.emit('error', error);
    this.close();
  }

  deliver(bytes) {
    count('in', bytes);
    if (this.listenerCount('data')) this.emit('data', bytes);
    else this.waiting.push(bytes);
  }
}

export function connect({ host, port }) {
  const socket = new Socket();
  console.log(`net.js: a connection to ${host}:${port}`);
  (async () => {
    const match = /^10\.0\.0\.(\d+)$/.exec(String(host));
    if (!match) throw new Error(`no node at ${host}`);
    const node = `n${match[1]}`;
    const response = await toNode(env, node, `/.tcp/${port}`, { headers: { upgrade: 'websocket' } });
    const ws = response.webSocket;
    if (!ws) throw new Error(`${node}: no WebSocket (${response.status} ${await response.text()})`);
    ws.accept();
    // The default type of a binary message can be Blob.
    ws.binaryType = 'arraybuffer';
    socket.ws = ws;
    ws.addEventListener('message', (e) => {
      socket.deliver(typeof e.data === 'string' ? new TextEncoder().encode(e.data) : new Uint8Array(e.data));
    });
    ws.addEventListener('close', (e) => { console.log(`net.js: the connection to ${host}:${port} closed (${e.code})`); socket.close(); });
    ws.addEventListener('error', (e) => socket.fail(new Error(String(e.message ?? e))));
    socket.emit('connect');
  })().catch((e) => socket.fail(e));
  return socket;
}

export default { connect };
