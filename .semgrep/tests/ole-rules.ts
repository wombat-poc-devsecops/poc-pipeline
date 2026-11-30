// Casos de prueba para .semgrep/ole-rules.yml (no es código de la aplicación).
import express from "express";
import jwt from "jsonwebtoken";
const app = express();
declare const db: any;
declare const stripe: any;

app.get("/me", (req, res) => {
  // ruleid: ole-identidad-desde-header-ts
  const userId = req.headers["x-user-id"];
  res.json({ userId });
});

app.get("/tenant", (req, res) => {
  // ruleid: ole-identidad-desde-header-ts
  const tenant = req.header("X-Tenant");
  res.json({ tenant });
});

app.get("/trace", (req, res) => {
  // ok: ole-identidad-desde-header-ts
  const trace = req.headers["x-request-id"];
  res.json({ trace });
});

// ruleid: ole-busqueda-por-id-sin-control-de-propiedad
app.get("/quotes/:id", async (req, res) => {
  const quote = await db.quote.findUnique({ where: { id: req.params.id } });
  res.json(quote);
});

// ruleid: ole-busqueda-por-id-sin-control-de-propiedad
app.get("/policies/:id", async (req, res) => {
  const policy = await db.Policy.findById(req.params.id);
  res.json(policy);
});

// ok: ole-busqueda-por-id-sin-control-de-propiedad
app.get("/safe/quotes/:id", async (req, res) => {
  const quote = await db.quote.findFirst({ where: { id: req.params.id, ownerId: req.user.id } });
  res.json(quote);
});

// ruleid: ole-webhook-sin-verificacion-de-firma
app.post("/webhooks/payments", express.json(), (req, res) => {
  handlePayment(req.body);
  res.sendStatus(200);
});

// ok: ole-webhook-sin-verificacion-de-firma
app.post("/webhooks/stripe", express.raw({ type: "application/json" }), (req, res) => {
  const event = stripe.webhooks.constructEvent(req.body, req.headers["stripe-signature"], process.env.STRIPE_WEBHOOK_SECRET);
  handlePayment(event);
  res.sendStatus(200);
});

function readToken(token: string) {
  // ruleid: ole-jwt-decode-sin-verificar
  return jwt.decode(token);
}

function verifyToken(token: string) {
  // ok: ole-jwt-decode-sin-verificar
  return jwt.verify(token, process.env.JWT_PUBLIC_KEY as string, { algorithms: ["RS256"], issuer: "ole", audience: "api" });
}

declare function handlePayment(x: unknown): void;
