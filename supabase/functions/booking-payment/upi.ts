// UPI payment request helpers. Pure functions, no I/O.
// Spec: NPCI UPI linking, `upi://pay?pa=&pn=&am=&cu=&tn=&tr=`.

const VPA_PATTERN = /^[A-Za-z0-9.\-_]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$/;
// Payee names are shown in the customer's UPI app; keep them short.
const MAX_PAYEE_NAME = 50;

export function isValidVpa(value: string): boolean {
  return VPA_PATTERN.test(value);
}

/** Two decimal places, as UPI apps expect: 1200 -> "1200.00". */
export function formatUpiAmount(amount: number): string {
  if (!Number.isFinite(amount) || amount <= 0) throw new RangeError("Amount must be positive.");
  return (Math.round(amount * 100) / 100).toFixed(2);
}

export function buildUpiUri(params: {
  vpa: string;
  payeeName: string;
  amount: string;
  note: string;
  reference: string;
}): string {
  const query = [
    ["pa", params.vpa],
    ["pn", params.payeeName.replace(/\s+/g, " ").trim().slice(0, MAX_PAYEE_NAME) || "WAYO Intercity"],
    ["am", params.amount],
    ["cu", "INR"],
    ["tn", params.note.slice(0, 80)],
    ["tr", params.reference.slice(0, 35)],
  ]
    .map(([key, value]) => `${key}=${encodeURIComponent(value)}`)
    .join("&");
  return `upi://pay?${query}`;
}
