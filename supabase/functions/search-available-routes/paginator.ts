export const PAGE_SIZE = 500;

export async function fetchPaged<T>(
  loadPage: (from: number, to: number) => Promise<{
    data: T[] | null;
    error: { message: string; details?: string; hint?: string; code?: string } | null;
  }>,
): Promise<T[]> {
  const rows: T[] = [];
  for (let from = 0; ; from += PAGE_SIZE) {
    const { data, error } = await loadPage(from, from + PAGE_SIZE - 1);
    if (error) {
      const context = [error.message, error.details, error.hint, error.code]
        .filter((value): value is string => typeof value === "string" && value.length > 0)
        .join(" | ");
      throw new Error(context || "Supabase query failed.");
    }
    const page = data ?? [];
    rows.push(...page);
    if (page.length < PAGE_SIZE) return rows;
  }
}
