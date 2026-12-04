export type PaymentSubmission = {
  booking_id: string;
  upi_transaction_id: string;
};

export type BookingPaymentWriter = {
  submit(input: PaymentSubmission): Promise<{
    id: string;
    status: string;
    payment_status: string;
  }>;
};
