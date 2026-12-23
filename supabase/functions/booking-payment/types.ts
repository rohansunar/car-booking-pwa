export type BookingPaymentRequest = {
  booking_id: string;
};

export type BookingPayment = {
  booking_id: string;
  /** Payable amount in INR, two decimal places. */
  amount: string;
  currency: "INR";
  payee_name: string;
  upi_id: string;
  /** Standard `upi://pay` URI that the QR code encodes. */
  upi_uri: string;
  /** QR code of `upi_uri`, as an SVG document. */
  qr_svg: string;
  /** When the seat hold ends; the customer must submit payment before this. */
  expires_at: string;
  /** How long the hold lasts from creation; sizes the payment countdown. */
  hold_minutes: number;
};

export interface BookingPaymentReader {
  get(input: BookingPaymentRequest): Promise<BookingPayment>;
}

/** A failure the caller can act on; the message is safe to show. */
export class PaymentError extends Error {
  constructor(
    readonly status: 400 | 404 | 409,
    message: string,
  ) {
    super(message);
  }
}
