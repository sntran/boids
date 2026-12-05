// A test, and not the site: the nodes n1 and n2, each a Durable Object of
// the class Node, a VM of BEAM.com (app.com of this folder) and an Erlang
// node: n1@10.0.0.1 and n2@10.0.0.2. The address in the name of a node is
// not a real address: net.js connects to the object of the node.
//
//   /n1/PATH  goes to the HTTP server of the node n1 (NodesTest.Http)
//   /n2/PATH  goes to the node n2
//
// wrangler.jsonc has the two objects in one Worker. wrangler.n1.jsonc and
// wrangler.n2.jsonc have one Worker for each node (the var HERE).
import app from './app.com' with { type: 'bytes' };
import { serve, Beam } from 'beam.com';
import { NODES, toNode } from './nodes.js';

// serve() gives app.com to the runtime. The requests do not go through
// its front: each request names its node.
serve(app, { binding: 'NODE' });

// workerd and Cloudflare evict an object after 70 to 140 s with no
// request. An outgoing WebSocket is not a request: with no alarm, the
// object of n2 went 130 s after its last request, with its VM and its
// boids. An alarm is an event of the object: one each KEEP ms keeps the
// object in memory while its VM runs.
const KEEP = 30000;

export class Node extends Beam {
  async fetch(request) {
    this.node ??= request.headers.get('x-node');
    if (!this.keeping) {
      this.keeping = true;
      await this.ctx.storage.setAlarm(Date.now() + KEEP);
    }
    return super.fetch(request);
  }

  // Not the alarm of Beam, which is the end of an instance (BEAM_INSTANCES).
  // An object that starts again for its alarm has no VM: no new alarm.
  async alarm() {
    if (this.vm) await this.ctx.storage.setAlarm(Date.now() + KEEP);
  }

  // The environment of the VM of this object: its own node name. Each
  // node after n1 connects to n1 (DIST_CONNECT); each node also listens.
  makeVm(vars, host) {
    const k = NODES.indexOf(this.node) + 1;
    const own = { DIST_NAME: `${this.node}@10.0.0.${k}` };
    if (k > 1) own.DIST_CONNECT = 'n1@10.0.0.1';
    return super.makeVm({ ...vars, ...own }, host);
  }
}

export default {
  fetch(request, env) {
    const url = new URL(request.url);
    const match = url.pathname.match(/^\/(n\d+)(\/.*)?$/);
    if (!match || !NODES.includes(match[1])) {
      return new Response('Use /n1/PATH or /n2/PATH.\n', { status: 404 });
    }
    return toNode(env, match[1], (match[2] ?? '/') + url.search, request);
  },
};
