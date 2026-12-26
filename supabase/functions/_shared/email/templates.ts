// One responsive layout for every event. The words depend on the event and on
// who reads them; every value from the database is escaped.
import type { EmailConfig } from "./config.ts";

export type Audience = "customer" | "operator" | "admin";
export type EventType =
  | "booking_confirmed"
  | "payment_verified"
  | "payment_rejected"
  | "payment_cancelled"
  | "booking_cancelled";

export type BookingContext = {
  booking_number: string;
  status: "pending" | "confirmed" | "cancelled";
  payment_status: "not_submitted" | "submitted" | "verified" | "rejected";
  total_amount: number;
  transaction_id: string | null;
  rejection_reason: string | null;
  service_date: string;
  expires_at: string | null;
  time_zone: string;
  from_name: string;
  to_name: string;
  departs_time: string | null;
  pickup_point: string | null;
  dropoff_point: string | null;
  vehicle_plate: string;
  seats: string[];
  customer_name: string | null;
  customer_phone: string | null;
  customer_email: string | null;
  operator_name: string | null;
  operator_phone: string | null;
  operator_email: string | null;
};

type Tone = "pending" | "success" | "info" | "danger" | "neutral";
/** `next` is null when the reader has nothing to do; the line is then left out. */
type Message = { title: string; badge: string; tone: Tone; intro: string; next: string | null };

const PAYMENT_LABELS = {
  not_submitted: "Not paid",
  submitted: "Submitted, awaiting verification",
  verified: "Verified",
  rejected: "Rejected",
};

// Badge colours, chosen to read on white with good contrast.
const TONE_STYLE: Record<Tone, { bg: string; fg: string }> = {
  pending: { bg: "#fef3c7", fg: "#92400e" },
  success: { bg: "#dcfce7", fg: "#166534" },
  info: { bg: "#e0f2fe", fg: "#075985" },
  danger: { bg: "#fee2e2", fg: "#991b1b" },
  neutral: { bg: "#e5e7eb", fg: "#374151" },
};

const BRAND = "#0b7b71";

function message(event: EventType, audience: Audience, b: BookingContext): Message {
  const ref = b.booking_number;
  const who = b.customer_name ?? "A customer";
  const forCustomer = audience === "customer";
  const forOperator = audience === "operator";

  switch (event) {
    case "booking_confirmed": {
      const unverified = b.payment_status === "submitted";
      if (forCustomer) {
        return {
          title: unverified ? "Booking confirmed, payment being checked" : "Booking confirmed",
          badge: unverified ? "Payment being checked" : "Confirmed",
          tone: unverified ? "info" : "success",
          intro: unverified
            ? `Booking ${ref} is confirmed. The operator has not verified your payment yet.`
            : `Booking ${ref} is confirmed.`,
          next: unverified
            ? "You will get another email once the operator has checked the payment."
            : "Be at your pickup point before departure and keep this booking number ready.",
        };
      }
      return {
        title: unverified ? "New booking: payment to review" : "New confirmed booking",
        badge: unverified ? "Payment to review" : "Confirmed",
        tone: unverified ? "pending" : "success",
        intro: unverified
          ? `${who} booked (${ref}) and submitted a payment reference.`
          : `Booking ${ref} is confirmed.`,
        next: !unverified
          ? null
          : forOperator
          ? "Check the transaction ID against your UPI account, then confirm or reject the payment."
          : "The operator has to confirm or reject the payment.",
      };
    }

    case "payment_verified":
      return {
        title: "Payment verified",
        badge: "Payment verified",
        tone: "success",
        intro: forCustomer
          ? `The operator verified your payment for booking ${ref}.`
          : `Payment for booking ${ref} was verified.`,
        next: forCustomer
          ? "Be at your pickup point before departure and keep this booking number ready."
          : null,
      };

    case "payment_rejected":
      return {
        title: "Payment rejected",
        badge: "Payment rejected",
        tone: "danger",
        intro: (forCustomer
          ? `The operator could not accept your payment for booking ${ref}.`
          : `Payment for booking ${ref} was rejected.`) +
          ` Reason: ${b.rejection_reason ?? "no reason was given."}`,
        next: forCustomer
          ? "Do not travel on this booking or pay again until you have spoken to the operator. If money left your account, share the transaction ID with them."
          : forOperator
          ? "Contact the customer to settle the payment. The seats stay reserved on this booking."
          : null,
      };

    case "payment_cancelled":
      return {
        title: "Payment cancelled, seats released",
        badge: "Cancelled",
        tone: "neutral",
        intro: b.expires_at && Date.parse(b.expires_at) <= Date.now()
          ? `No payment reference was submitted in time for booking ${ref}, so it was cancelled.`
          : `The payment for booking ${ref} was cancelled, and so was the booking.`,
        next: "Make a new booking if you still want to travel. If money left your account, contact the operator.",
      };

    case "booking_cancelled":
      return {
        title: "Booking cancelled",
        badge: "Cancelled",
        tone: "neutral",
        intro: `Booking ${ref} has been cancelled.`,
        next: forCustomer
          ? "If you have paid, contact the operator about a refund."
          : forOperator
          ? "If the customer has paid, arrange the refund with them."
          : null,
      };
  }
}

/** False once the booking has moved on and the email would mislead. */
export function isStillTrue(event: EventType, b: BookingContext): boolean {
  switch (event) {
    case "booking_confirmed":
      return b.status === "confirmed" && b.payment_status !== "rejected";
    case "payment_verified":
      return b.status !== "cancelled" && b.payment_status === "verified";
    case "payment_rejected":
      return b.payment_status === "rejected";
    case "payment_cancelled":
    case "booking_cancelled":
      return b.status === "cancelled";
  }
}

function details(audience: Audience, b: BookingContext): [string, string][] {
  const join = (...parts: (string | null)[]) => parts.filter(Boolean).join(", ");
  const rows: [string, string | null][] = [
    ["Booking number", b.booking_number],
    ["Route", `${b.from_name} to ${b.to_name}`],
    ["Travel date", date(b.service_date)],
    ["Departure", b.departs_time?.slice(0, 5) ?? null],
    ["Pickup point", b.pickup_point],
    ["Drop-off point", b.dropoff_point],
    ["Seats", b.seats.join(", ")],
    ["Vehicle", b.vehicle_plate],
    ["Amount", `₹${Number(b.total_amount).toFixed(2)}`],
    ["Payment status", PAYMENT_LABELS[b.payment_status]],
    ["UPI transaction ID", b.transaction_id],
  ];
  // Customers get the operator's phone and email on their own lines, so they can reach them.
  if (audience === "customer") {
    rows.push(
      ["Operator", b.operator_name],
      ["Operator phone", b.operator_phone],
      ["Operator email", b.operator_email],
    );
  } else if (audience === "admin") {
    rows.push(["Operator", join(b.operator_name, b.operator_phone, b.operator_email)]);
  }
  if (audience !== "customer") {
    rows.push(["Customer", join(b.customer_name, b.customer_phone, b.customer_email)]);
  }
  return rows.filter((row): row is [string, string] => Boolean(row[1]));
}

export function renderEmail(
  event: EventType,
  audience: Audience,
  booking: BookingContext,
  config: Pick<EmailConfig, "fromName" | "appUrl" | "supportEmail">,
): { subject: string; html: string; text: string } {
  const { title, badge, tone, intro, next } = message(event, audience, booking);
  const rows = details(audience, booking);
  const greeting = audience === "customer"
    ? `Hello ${booking.customer_name ?? "there"},`
    : "Hello,";
  const link = audience === "customer" ? config.appUrl : undefined;
  const support = config.supportEmail
    ? `Need help? Write to <a href="mailto:${escape(config.supportEmail)}" style="color:${BRAND};">${escape(config.supportEmail)}</a>.`
    : "";
  const brand = escape(config.fromName);

  const text = [
    greeting,
    intro,
    rows.map(([label, value]) => `${label}: ${value}`).join("\n"),
    next ? `Next step: ${next}` : null,
    link ? `Open ${config.fromName}: ${link}` : null,
    config.supportEmail ? `Need help? Write to ${config.supportEmail}.` : null,
    `${config.fromName}\nThis is an automated message about booking ${booking.booking_number}.`,
  ].filter(Boolean).join("\n\n");

  const style = TONE_STYLE[tone];
  const detailRows = rows
    .map(
      ([label, value], index) => `
          <tr>
            <td class="label" style="padding:12px 16px;width:38%;font-size:13px;line-height:18px;color:#6b7280;vertical-align:top;${index > 0 ? "border-top:1px solid #eef0f3;" : ""}">${escape(label)}</td>
            <td class="value" style="padding:12px 16px;font-size:14px;line-height:20px;font-weight:600;color:#111827;vertical-align:top;word-break:break-word;${index > 0 ? "border-top:1px solid #eef0f3;" : ""}">${escape(value)}</td>
          </tr>`,
    )
    .join("");

  const nextBlock = next
    ? `
        <tr>
          <td class="px" style="padding:20px 32px 0;">
            <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background-color:#f0f9f8;border-radius:8px;">
              <tr>
                <td style="padding:14px 16px;border-left:4px solid ${BRAND};border-radius:8px;font-size:14px;line-height:21px;color:#1f2933;">
                  <strong style="color:${BRAND};">Next step</strong><br>${escape(next)}
                </td>
              </tr>
            </table>
          </td>
        </tr>`
    : "";

  const buttonBlock = link
    ? `
        <tr>
          <td class="px" style="padding:24px 32px 0;">
            <table role="presentation" cellpadding="0" cellspacing="0">
              <tr>
                <td style="background-color:${BRAND};border-radius:8px;">
                  <a href="${escape(link)}" style="display:inline-block;padding:12px 24px;font-size:14px;font-weight:600;color:#ffffff;text-decoration:none;">Open ${brand}</a>
                </td>
              </tr>
            </table>
          </td>
        </tr>`
    : "";

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="x-apple-disable-message-reformatting">
  <meta http-equiv="X-UA-Compatible" content="IE=edge">
  <title>${escape(title)}</title>
  <style>
    @media only screen and (max-width: 620px) {
      .container { width: 100% !important; max-width: 100% !important; border-radius: 0 !important; }
      .px { padding-left: 20px !important; padding-right: 20px !important; }
      .label, .value { display: block !important; width: 100% !important; padding-bottom: 0 !important; }
      .label { padding-top: 12px !important; }
      .value { padding-top: 2px !important; padding-bottom: 12px !important; }
    }
  </style>
</head>
<body style="margin:0;padding:0;background-color:#f3f5f8;font-family:'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#1f2933;-webkit-text-size-adjust:100%;">
  <div style="display:none;max-height:0;overflow:hidden;opacity:0;">${escape(intro)}</div>
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background-color:#f3f5f8;">
    <tr>
      <td align="center" style="padding:24px 12px;">
        <table role="presentation" class="container" width="600" cellpadding="0" cellspacing="0" style="width:600px;max-width:600px;background-color:#ffffff;border-radius:12px;overflow:hidden;">
          <tr>
            <td class="px" style="background-color:${BRAND};padding:22px 32px;">
              <p style="margin:0;font-size:18px;line-height:24px;font-weight:700;color:#ffffff;">${brand}</p>
            </td>
          </tr>
          <tr>
            <td class="px" style="padding:32px 32px 0;">
              <span style="display:inline-block;padding:5px 12px;border-radius:999px;background-color:${style.bg};color:${style.fg};font-size:12px;line-height:16px;font-weight:700;letter-spacing:0.3px;text-transform:uppercase;">${escape(badge)}</span>
              <h1 style="margin:16px 0 10px;font-size:22px;line-height:30px;font-weight:700;color:#111827;">${escape(title)}</h1>
              <p style="margin:0 0 8px;font-size:15px;line-height:24px;color:#4b5563;">${escape(greeting)}</p>
              <p style="margin:0;font-size:15px;line-height:24px;color:#4b5563;">${escape(intro)}</p>
            </td>
          </tr>
          <tr>
            <td class="px" style="padding:24px 32px 0;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border:1px solid #e5e7eb;border-radius:10px;">
                ${detailRows}
              </table>
            </td>
          </tr>${nextBlock}${buttonBlock}
          <tr>
            <td class="px" style="padding:28px 32px 28px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border-top:1px solid #e5e7eb;">
                <tr>
                  <td style="padding-top:20px;font-size:12px;line-height:18px;color:#6b7280;">
                    ${support ? `${support}<br>` : ""}
                    ${brand}. This is an automated message about booking ${escape(booking.booking_number)}.
                  </td>
                </tr>
              </table>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;

  const subject = `${title} - ${booking.booking_number}`.replace(/[\r\n]+/g, " ");
  return { subject, html, text };
}

function escape(value: string): string {
  return value.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

/** A travel date is a calendar day, so it is formatted without a time zone shift. */
function date(value: string): string {
  return new Intl.DateTimeFormat("en-IN", { dateStyle: "full", timeZone: "UTC" })
    .format(new Date(`${value}T00:00:00Z`));
}

function dateTime(value: string, timeZone: string): string {
  return new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short", timeZone })
    .format(new Date(value));
}
