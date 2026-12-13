import { corsHeaders } from "../_shared/cors.ts";
import type {
  AdminRecordResource,
  BookingRecordFilters,
  PlatformAdminDashboardStore,
} from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export async function handlePlatformAdminDashboard(
  request: Request,
  store: PlatformAdminDashboardStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET") return json({ error: "Use GET." }, 405);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    if (!(await store.isPlatformAdmin(userId)))
      return json(
        { error: "Only platform administrators can view this dashboard." },
        403,
      );
    const url = new URL(request.url);
    const resource = url.searchParams.get("resource");
    if (resource) {
      if (!["operators", "vehicles", "bookings"].includes(resource)) {
        return json(
          { error: "Resource must be operators, vehicles, or bookings." },
          400,
        );
      }
      const page = parsePositiveInteger(url.searchParams.get("page"), 1);
      const pageSize = parsePositiveInteger(
        url.searchParams.get("page_size"),
        10,
      );
      if (!page || !pageSize || pageSize > 100) {
        return json(
          {
            error:
              "Page must be positive and page_size must be between 1 and 100.",
          },
          400,
        );
      }
      const filters =
        resource === "bookings" ? parseBookingFilters(url) : { filters: {} };
      if ("error" in filters) {
        return json({ error: filters.error }, 400);
      }
      return json(
        await store.listRecords(
          resource as AdminRecordResource,
          page,
          pageSize,
          filters.filters,
        ),
      );
    }
    return json(await store.getDashboard());
  } catch (error) {
    console.error("platform-admin-dashboard failed:", error);
    return json({ error: "Unable to load platform dashboard." }, 500);
  }
}

function parsePositiveInteger(
  value: string | null,
  fallback: number,
): number | null {
  if (value === null) return fallback;
  if (!/^\d+$/.test(value)) return null;
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : null;
}

function parseBookingFilters(
  url: URL,
): { filters: BookingRecordFilters } | { filters: null; error: string } {
  const filters: BookingRecordFilters = {};
  const bookingNumber = url.searchParams.get("booking_number")?.trim();
  if (bookingNumber) {
    if (!/^(?:RB-?)?\d+$/i.test(bookingNumber)) {
      return { filters: null, error: "Enter a valid PNR or booking number." };
    }
    const numericBookingNumber = Number(bookingNumber.replace(/^RB-?/i, ""));
    if (
      !Number.isSafeInteger(numericBookingNumber) ||
      numericBookingNumber < 1
    ) {
      return { filters: null, error: "Enter a valid PNR or booking number." };
    }
    filters.bookingNumber = numericBookingNumber;
  }

  const createdFrom = parseTimestamp(url.searchParams.get("created_from"));
  const createdBefore = parseTimestamp(url.searchParams.get("created_before"));
  if (createdFrom === false || createdBefore === false) {
    return { filters: null, error: "Created date range is invalid." };
  }
  if (createdFrom) filters.createdFrom = createdFrom;
  if (createdBefore) filters.createdBefore = createdBefore;
  if (
    filters.createdFrom &&
    filters.createdBefore &&
    filters.createdFrom >= filters.createdBefore
  ) {
    return { filters: null, error: "Created date range is invalid." };
  }

  const serviceDate = url.searchParams.get("service_date");
  if (serviceDate) {
    const parsedDate = new Date(`${serviceDate}T00:00:00.000Z`);
    if (
      !/^\d{4}-\d{2}-\d{2}$/.test(serviceDate) ||
      Number.isNaN(parsedDate.getTime()) ||
      parsedDate.toISOString().slice(0, 10) !== serviceDate
    ) {
      return { filters: null, error: "Service date is invalid." };
    }
    filters.serviceDate = serviceDate;
  }

  const paymentStatus = url.searchParams.get("payment_status");
  if (paymentStatus) {
    if (
      !(
        ["not_submitted", "submitted", "verified", "rejected"] as string[]
      ).includes(paymentStatus)
    ) {
      return { filters: null, error: "Payment status is invalid." };
    }
    filters.paymentStatus = paymentStatus as NonNullable<
      BookingRecordFilters["paymentStatus"]
    >;
  }

  return { filters };
}

function parseTimestamp(value: string | null): string | false | null {
  if (!value) return null;
  const timestamp = new Date(value);
  return Number.isNaN(timestamp.getTime()) ? false : timestamp.toISOString();
}
