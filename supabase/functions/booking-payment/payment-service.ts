import QRCode from "qrcode";
import { buildUpiUri, formatUpiAmount, isValidVpa } from "../_shared/upi.ts";
import { readBookingHoldMinutes } from "../_shared/booking-hold.ts";
import {
  PaymentError,
  type BookingPayment,
  type BookingPaymentReader,
  type BookingPaymentRequest,
} from "./types.ts";

const FALLBACK_PAYEE_NAME = "WAYO Intercity";

function must<T>(result: { data: T | null; error: unknown }): T | null {
  if (result.error) throw result.error;
  return result.data;
}

/**
 * Builds the UPI payment request for a guest booking that is still waiting
 * for payment. The amount is the booking's stored total, never client input.
 */
export class BookingPaymentService implements BookingPaymentReader {
  constructor(private readonly db: any) {}

  async get(input: BookingPaymentRequest): Promise<BookingPayment> {
    const booking = must(
      await this.db
        .from("bookings")
        .select("id,booking_number,operator_id,booked_by,status,payment_status,total_amount,expires_at")
        .eq("id", input.booking_id)
        .maybeSingle(),
    );
    if (!booking || booking.booked_by !== null) throw new PaymentError(404, "Guest booking not found.");
    // Expiry is checked first: the release job cancels expired holds.
    const expired = booking.expires_at !== null && new Date(booking.expires_at).getTime() <= Date.now();
    if (booking.payment_status === "not_submitted" && expired)
      throw new PaymentError(409, "Your seat hold has expired. Please start again.");
    if (booking.status !== "pending" || booking.payment_status !== "not_submitted")
      throw new PaymentError(409, "This booking is no longer awaiting payment.");
    if (!booking.expires_at)
      throw new PaymentError(409, "Your seat hold has expired. Please start again.");

    const operator = must(
      await this.db
        .from("operators")
        .select("owner_id,upi_id")
        .eq("id", booking.operator_id)
        .maybeSingle(),
    );
    const upiId = operator?.upi_id?.trim() ?? "";
    if (!isValidVpa(upiId))
      throw new PaymentError(409, "The operator has not set up UPI payments yet.");

    const payeeName =
      must(await this.db.rpc("user_display_name", { p_user_id: operator.owner_id })) ||
      FALLBACK_PAYEE_NAME;

    const amount = formatUpiAmount(Number(booking.total_amount));
    const uri = buildUpiUri({
      vpa: upiId,
      payeeName,
      amount,
      note: `Booking ${booking.booking_number}`,
      reference: `${booking.booking_number}`,
    });
    const qrSvg = await QRCode.toString(uri, {
      type: "svg",
      errorCorrectionLevel: "M",
      margin: 1,
      width: 256,
    });

    return {
      booking_id: booking.id,
      amount,
      currency: "INR",
      payee_name: payeeName,
      upi_id: upiId,
      upi_uri: uri,
      qr_svg: qrSvg,
      expires_at: new Date(booking.expires_at).toISOString(),
      hold_minutes: await readBookingHoldMinutes(this.db),
    };
  }
}
