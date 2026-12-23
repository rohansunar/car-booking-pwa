-- Seat maps describe a vehicle layout as rows of cells. Rows may hold different
-- numbers of cells, so bench rows and rows of four are supported:
--   {"rows": [
--     [{"type": "seat", "code": "1A", "position": "window", "facing": "forward"},
--      {"type": "space"},
--      {"type": "driver", "facing": "forward"}],
--     [{"type": "seat", "code": "2A", "position": "middle", "facing": "forward"}, ...]
--   ]}
-- Cell types: seat (bookable), driver (shown, not bookable), space (empty gap).
-- position: window | middle | aisle | none. facing: forward | backward | left | right.

create function public.layout_seat_codes(p_seat_map jsonb)
returns table (seat_code text)
language sql immutable set search_path = public as $$
  select (jsonb_path_query(p_seat_map, 'lax $.rows[*][*] ? (@.type == "seat").code') #>> '{}') as seat_code;
$$;

create function public.seat_map_is_valid(p_seat_map jsonb)
returns boolean
language sql immutable set search_path = public as $$
  select jsonb_typeof(p_seat_map) = 'object'
    and jsonb_typeof(p_seat_map -> 'rows') = 'array'
    and (select count(*) from public.layout_seat_codes(p_seat_map)) >= 1
    and (select count(distinct seat_code) from public.layout_seat_codes(p_seat_map))
      = (select count(*) from public.layout_seat_codes(p_seat_map));
$$;
