// One responsive layout for every event. The words depend on the event and on
// who reads them; every value from the database is escaped.
import type { EmailConfig } from "./config.ts";

export type Audience = "customer" | "operator" | "admin";
export type EventType =
  | "booking_created"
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

type Message = { title: string; intro: string; next: string };

const PAYMENT_LABELS = {
  not_submitted: "Not paid",
  submitted: "Submitted, awaiting verification",
  verified: "Verified",
  rejected: "Rejected",
};

function message(event: EventType, audience: Audience, b: BookingContext): Message {
  const ref = b.booking_number;
  const who = b.customer_name ?? "A customer";
  const forCustomer = audience === "customer";
  const forOperator = audience === "operator";

  switch (event) {
    case "booking_created":
      return {
        title: "Your seats are on hold",
        intro: `We are holding your seats for booking ${ref}. The booking is not confirmed yet.`,
        next: `Pay by UPI and submit the transaction ID${
          b.expires_at ? ` before ${dateTime(b.expires_at, b.time_zone)}` : ""
        }, or the seats are released.`,
      };

    case "booking_confirmed": {
      const unverified = b.payment_status === "submitted";
      if (forCustomer) {
        return {
          title: unverified ? "Booking confirmed, payment being checked" : "Booking confirmed",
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
        intro: unverified
          ? `${who} booked (${ref}) and submitted a payment reference.`
          : `Booking ${ref} is confirmed.`,
        next: !unverified
          ? "No action is needed."
          : forOperator
          ? "Check the transaction ID against your UPI account, then confirm or reject the payment."
          : "The operator has to confirm or reject the payment.",
      };
    }

    case "payment_verified":
      return {
        title: "Payment verified",
        intro: forCustomer
          ? `The operator verified your payment for booking ${ref}.`
          : `Payment for booking ${ref} was verified.`,
        next: forCustomer
          ? "Be at your pickup point before departure and keep this booking number ready."
          : "No action is needed.",
      };

    case "payment_rejected":
      return {
        title: "Payment rejected",
        intro: (forCustomer
          ? `The operator could not accept your payment for booking ${ref}.`
          : `Payment for booking ${ref} was rejected.`) +
          ` Reason: ${b.rejection_reason ?? "no reason was given."}`,
        next: forCustomer
          ? "Do not travel on this booking or pay again until you have spoken to the operator. If money left your account, share the transaction ID with them."
          : forOperator
          ? "Contact the customer to settle the payment. The seats stay reserved on this booking."
          : "No action is needed unless the customer or operator asks for help.",
      };

    case "payment_cancelled":
      return {
        title: "Payment cancelled, seats released",
        intro: b.expires_at && Date.parse(b.expires_at) <= Date.now()
          ? `No payment reference was submitted in time for booking ${ref}, so it was cancelled.`
          : `The payment for booking ${ref} was cancelled, and so was the booking.`,
        next: "Make a new booking if you still want to travel. If money left your account, contact the operator.",
      };

    case "booking_cancelled":
      return {
        title: "Booking cancelled",
        intro: `Booking ${ref} has been cancelled.`,
        next: forCustomer
          ? "If you have paid, contact the operator about a refund."
          : forOperator
          ? "If the customer has paid, arrange the refund with them."
          : "No action is needed unless the customer or operator asks for help.",
      };
  }
}

/** False once the booking has moved on and the email would mislead. */
export function isStillTrue(event: EventType, b: BookingContext): boolean {
  switch (event) {
    case "booking_created":
      return b.status === "pending" && b.payment_status === "not_submitted" &&
        (!b.expires_at || Date.parse(b.expires_at) > Date.now());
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
  const { title, intro, next } = message(event, audience, booking);
  const rows = details(audience, booking);
  const greeting = audience === "customer"
    ? `Hello ${booking.customer_name ?? "there"},`
    : "Hello,";
  const footer = config.supportEmail ? `Need help? Write to ${config.supportEmail}.` : "";
  const link = audience === "customer" ? config.appUrl : undefined;

  const text = [
    greeting,
    intro,
    rows.map(([label, value]) => `${label}: ${value}`).join("\n"),
    `Next step: ${next}`,
    link,
    footer,
    config.fromName,
  ].filter(Boolean).join("\n\n");

  const html = `<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${escape(title)}</title></head>
<body style="margin:0;padding:0;background:#f4f5f7;font-family:Arial,Helvetica,sans-serif;color:#1f2933;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:16px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:600px;background:#ffffff;border-radius:8px;">
<tr><td style="padding:20px 24px;border-bottom:1px solid #e4e7eb;font-size:14px;font-weight:bold;">${escape(config.fromName)}</td></tr>
<tr><td style="padding:24px;font-size:15px;line-height:1.5;">
<h1 style="margin:0 0 16px;font-size:20px;">${escape(title)}</h1>
<p style="margin:0 0 12px;">${escape(greeting)}</p>
<p style="margin:0 0 16px;">${escape(intro)}</p>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="font-size:14px;">
${
    rows.map(([label, value]) =>
      `<tr><td style="padding:6px 12px 6px 0;color:#616e7c;vertical-align:top;width:40%;border-bottom:1px solid #f0f1f3;">${escape(label)}</td><td style="padding:6px 0;vertical-align:top;word-break:break-word;border-bottom:1px solid #f0f1f3;">${escape(value)}</td></tr>`
    ).join("\n")
  }
</table>
<p style="margin:20px 0 0;"><strong>Next step:</strong> ${escape(next)}</p>
${link ? `<p style="margin:16px 0 0;"><a href="${escape(link)}">Open ${escape(config.fromName)}</a></p>` : ""}
</td></tr>
${footer ? `<tr><td style="padding:16px 24px;border-top:1px solid #e4e7eb;font-size:12px;color:#616e7c;">${escape(footer)}</td></tr>` : ""}
</table></td></tr></table>
</body></html>`;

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
