import type { PlatformAdminDashboard, PlatformAdminDashboardStore } from "./types.ts";

export class PlatformAdminDashboardService implements PlatformAdminDashboardStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }

  async isPlatformAdmin(userId: string): Promise<boolean> {
    const { data, error } = await this.db.from("platform_members")
      .select("user_id,role:roles!inner(scope,name)")
      .eq("user_id", userId)
      .eq("status", "active")
      .eq("role.scope", "platform")
      .eq("role.name", "Super Admin")
      .maybeSingle();
    return !error && Boolean(data);
  }

  async getDashboard(): Promise<PlatformAdminDashboard> {
    const [operatorCount, vehicleCount, bookingCount, operators, vehicles, bookings] = await Promise.all([
      this.db.from("operators").select("id", { count: "exact", head: true }),
      this.db.from("vehicles").select("id", { count: "exact", head: true }),
      this.db.from("bookings").select("id", { count: "exact", head: true }),
      this.db.from("operators").select("id,name,status,created_at")
        .order("created_at", { ascending: false }).limit(8),
      this.db.from("vehicles").select("id,plate_no,seat_count,operator:operators!inner(id,name)")
        .order("plate_no").limit(8),
      this.db.from("bookings").select("id,status,payment_status,total_amount,service_date,created_at,operator:operators!inner(id,name),customer:customers!inner(name)")
        .order("created_at", { ascending: false }).limit(8),
    ]);

    for (const result of [operatorCount, vehicleCount, bookingCount, operators, vehicles, bookings]) {
      if (result.error) throw result.error;
    }

    return {
      metrics: {
        operators: operatorCount.count ?? 0,
        vehicles: vehicleCount.count ?? 0,
        bookings: bookingCount.count ?? 0,
      },
      operators: operators.data ?? [],
      vehicles: vehicles.data ?? [],
      bookings: bookings.data ?? [],
    };
  }
}
