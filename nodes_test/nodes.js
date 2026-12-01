// The nodes of the test, and the way to each one. A node nK has the name
// nK@10.0.0.K. Its Durable Object is in this Worker when the var HERE
// names it (by default, HERE names all the nodes), else in the Worker of
// the service binding NK (wrangler.n1.jsonc, wrangler.n2.jsonc).
export const NODES = ['n1', 'n2'];

export function here(env, node) {
  return (env.HERE ?? NODES.join(',')).split(',').includes(node);
}

// A request to the path of the node: to its object, or to the front of
// the Worker of the node.
export function toNode(env, node, path, init) {
  if (here(env, node)) {
    const request = new Request(`http://${node}${path}`, init);
    request.headers.set('x-node', node);
    return env.NODE.getByName(node).fetch(request);
  }
  const peer = env[node.toUpperCase()];
  if (!peer) return Promise.resolve(new Response(`No way to the node ${node}.\n`, { status: 404 }));
  return peer.fetch(new Request(`http://${node}/${node}${path}`, init));
}
