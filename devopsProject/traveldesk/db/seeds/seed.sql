-- Seed data: 120 hotel bookings across 5 orgs, 8 cities, 5 statuses
-- Delhi is weighted so the reporting query returns meaningful results

DO $$
DECLARE
    org_ids     UUID[] := ARRAY[
        'a1000000-0000-0000-0000-000000000001'::UUID,
        'a2000000-0000-0000-0000-000000000002'::UUID,
        'a3000000-0000-0000-0000-000000000003'::UUID,
        'a4000000-0000-0000-0000-000000000004'::UUID,
        'a5000000-0000-0000-0000-000000000005'::UUID
    ];
    cities      TEXT[] := ARRAY[
        'delhi', 'delhi', 'delhi', 'delhi', 'delhi',
        'mumbai', 'bangalore', 'hyderabad',
        'chennai', 'pune', 'kolkata', 'ahmedabad'
    ];
    statuses    TEXT[] := ARRAY[
        'pending', 'confirmed', 'confirmed', 'confirmed',
        'completed', 'completed', 'cancelled', 'no_show'
    ];
    hotels      TEXT[] := ARRAY[
        'hotel-taj', 'hotel-oberoi', 'hotel-marriott', 'hotel-hyatt',
        'hotel-hilton', 'hotel-radisson', 'hotel-leela', 'hotel-itc',
        'hotel-novotel', 'hotel-westin'
    ];
    event_types TEXT[] := ARRAY[
        'payment_processed', 'booking_confirmed', 'check_in', 'booking_cancelled'
    ];

    v_booking_id UUID;
    v_city       TEXT;
    v_checkin    DATE;
    v_nights     INT;
    v_created_at TIMESTAMP;
    i            INT;
BEGIN
    FOR i IN 1..120 LOOP
        v_booking_id := uuid_generate_v4();
        v_city       := cities[1 + mod(i - 1, array_length(cities, 1))];

        -- Rows 1-80: within the last 30 days (hit by the reporting query)
        -- Rows 81-120: older than 30 days (excluded by the query — tests date filter)
        IF i <= 80 THEN
            v_checkin := CURRENT_DATE - (floor(random() * 28)::INT || ' days')::INTERVAL;
        ELSE
            v_checkin := CURRENT_DATE - (31 + floor(random() * 60)::INT || ' days')::INTERVAL;
        END IF;

        v_nights     := 1 + floor(random() * 6)::INT;
        v_created_at := v_checkin::TIMESTAMP - (floor(random() * 7)::INT || ' days')::INTERVAL;

        INSERT INTO hotel_bookings (
            id, org_id, hotel_id, city,
            checkin_date, checkout_date,
            amount, status, created_at
        ) VALUES (
            v_booking_id,
            org_ids[1 + mod(i - 1, array_length(org_ids, 1))],
            hotels[1 + mod(i - 1, array_length(hotels, 1))],
            v_city,
            v_checkin,
            v_checkin + (v_nights || ' days')::INTERVAL,
            (2000 + floor(random() * 18000))::NUMERIC(12, 2),
            statuses[1 + mod(i - 1, array_length(statuses, 1))],
            v_created_at
        );

        -- booking_created event for every booking
        INSERT INTO booking_events (booking_id, event_type, payload, created_at)
        VALUES (
            v_booking_id,
            'booking_created',
            jsonb_build_object('source', 'web', 'user_agent', 'Mozilla/5.0'),
            v_created_at + INTERVAL '1 minute'
        );

        -- Second lifecycle event for ~80% of bookings
        IF mod(i, 5) != 0 THEN
            INSERT INTO booking_events (booking_id, event_type, payload, created_at)
            VALUES (
                v_booking_id,
                event_types[1 + mod(i - 1, array_length(event_types, 1))],
                jsonb_build_object('processed_by', 'system', 'booking_index', i),
                v_created_at + INTERVAL '10 minutes'
            );
        END IF;

    END LOOP;

    RAISE NOTICE 'Seeded 120 bookings and approximately 216 booking events.';
END $$;
