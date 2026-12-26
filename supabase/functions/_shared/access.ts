// Caller checks shared by Edge Functions that use the service-role client.
// The bearer token is validated explicitly because that client bypasses RLS.

export async function getUserId(db: any, token: string): Promise<string | null> {
  const { data, error } = await db.auth.getUser(token);
  return error || !data.user ? null : data.user.id;
}

export async function isPlatformAdmin(db: any, userId: string): Promise<boolean> {
  const { data: member, error: memberError } = await db
    .from("platform_members")
    .select("role_id")
    .eq("user_id", userId)
    .eq("status", "active")
    .maybeSingle();
  if (memberError || !member) return false;
  const { data: role, error: roleError } = await db
    .from("roles")
    .select("id")
    .eq("id", member.role_id)
    .eq("scope", "platform")
    .eq("name", "Super Admin")
    .maybeSingle();
  return !roleError && Boolean(role);
}

/** The user's earliest active operator membership, the default operator. */
export async function getOperatorId(db: any, userId: string): Promise<string | null> {
  const { data, error } = await db
    .from("operator_members")
    .select("operator_id")
    .eq("user_id", userId)
    .eq("status", "active")
    .order("created_at")
    .limit(1)
    .maybeSingle();
  if (error) throw error;
  return data?.operator_id ?? null;
}

export async function hasOperatorPermission(
  db: any,
  userId: string,
  operatorId: string,
  permission: string,
): Promise<boolean> {
  const { data: membership, error: membershipError } = await db
    .from("operator_members")
    .select("role_id")
    .eq("user_id", userId)
    .eq("operator_id", operatorId)
    .eq("status", "active")
    .maybeSingle();
  if (membershipError || !membership) return false;
  const { data, error } = await db
    .from("role_permissions")
    .select("permission_key")
    .eq("role_id", membership.role_id)
    .eq("permission_key", permission)
    .maybeSingle();
  return !error && Boolean(data);
}

export function bearerToken(request: Request): string | null {
  return request.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1] ?? null;
}

export async function readJsonObject(request: Request): Promise<Record<string, unknown> | null> {
  try {
    const value = await request.json();
    return value && typeof value === "object" && !Array.isArray(value)
      ? (value as Record<string, unknown>)
      : null;
  } catch {
    return null;
  }
}

export function validationDetails(issues: Array<{ path: PropertyKey[]; message: string }>) {
  return issues.map(({ path, message }) => ({ field: path.join("."), message }));
}

export function errorCode(error: unknown): string {
  return typeof error === "object" && error !== null && "code" in error
    ? String((error as { code: unknown }).code)
    : "";
}

export function errorMessage(error: unknown): string {
  return typeof error === "object" && error !== null && "message" in error
    ? String((error as { message: unknown }).message)
    : "";
}
