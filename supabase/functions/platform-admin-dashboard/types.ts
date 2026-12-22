export type PlatformAdminDashboard = {
  metrics: { operators: number; vehicles: number; bookings: number };
  operators: Array<{
    id: string;
    name: string;
    status: string;
    created_at: string;
  }>;
  vehicles: Array<{
    id: string;
    plate_no: string;
    status: string;
    seat_count: number;
    operator: { id: string; name: string };
  }>;
  bookings: Array<{
    id: string;
    status: string;
    payment_status: string;
    total_amount: number;
    service_date: string;
    created_at: string;
    operator: { id: string; name: string };
    customer: { name: string };
  }>;
};

export type AdminRecordResource = "operators" | "vehicles" | "bookings";

export type BookingRecordFilters = {
  bookingNumber?: string;
  createdFrom?: string;
  createdBefore?: string;
  serviceDate?: string;
  paymentStatus?: "not_submitted" | "submitted" | "verified" | "rejected";
};

export type AdminRecordsPage = {
  records: unknown[];
  total: number;
  page: number;
  page_size: number;
  total_pages: number;
};

export interface PlatformAdminDashboardStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  getDashboard(): Promise<PlatformAdminDashboard>;
  listRecords(
    resource: AdminRecordResource,
    page: number,
    pageSize: number,
    filters?: BookingRecordFilters,
  ): Promise<AdminRecordsPage>;
}
