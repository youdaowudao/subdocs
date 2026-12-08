export function onRequestGet({ request }) {
  const url = new URL(request.url)
  if (!/^[a-f0-9]+\.subdocs\.pages\.dev$/.test(url.hostname)) {
    return new Response("Preview only", { status: 404 })
  }
  const port = url.searchParams.get("port")
  if (!/^\d{4,5}$/.test(port ?? "") || Number(port) < 1024 || Number(port) > 65535) {
    return new Response("A test port is required", { status: 400 })
  }
  return new Response(null, {
    status: 302,
    headers: {
      Location: "http://127.0.0.1:" + port + "/callback?code=synthetic-code&state=synthetic-state",
      "Cache-Control": "no-store",
    },
  })
}
