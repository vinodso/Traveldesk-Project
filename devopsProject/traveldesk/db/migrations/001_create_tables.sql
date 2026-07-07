-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Hotel bookings: core booking records per organization
CREATE TABLE IF NOT EXISTS hotel_bookings (
    id            UUID          PRIMARY KEY DEFAULT uuid_generate_v4(),
    org_id        UUID          NOT NULL,
    hotel_id      VARCHAR(100)  NOT NULL,
    city          VARCHAR(100)  NOT NULL,
    checkin_date  DATE          NOT NULL,
    checkout_date DATE          NOT NULL,
    amount        NUMERIC(12,2) NOT NULL,
    status        VARCHAR(50)   NOT NULL,
    created_at    TIMESTAMP     NOT NULL DEFAULT NOW(),

    CONSTRAINT chk_checkout_after_checkin CHECK (checkout_date > checkin_date),
    CONSTRAINT chk_amount_positive        CHECK (amount > 0),
    CONSTRAINT chk_status_valid           CHECK (status IN ('pending', 'confirmed', 'cancelled', 'completed', 'no_show'))
);

-- Booking events: append-only audit trail for each booking lifecycle change
CREATE TABLE IF NOT EXISTS booking_events (
    id         BIGSERIAL    PRIMARY KEY,
    booking_id UUID         NOT NULL REFERENCES hotel_bookings(id) ON DELETE CASCADE,
    event_type VARCHAR(100) NOT NULL,
    payload    JSONB,
    created_at TIMESTAMP    NOT NULL DEFAULT NOW()
);

-- Composite index for the reporting query:
--   WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days'
-- city uses equality (goes first), created_at uses range (goes second).
-- This lets Postgres satisfy both filter conditions in a single index scan
-- before the GROUP BY aggregation on the small result set.
CREATE INDEX IF NOT EXISTS idx_bookings_city_created_at
    ON hotel_bookings (city, created_at DESC);

-- Index on booking_events.booking_id for JOIN and lookup queries
CREATE INDEX IF NOT EXISTS idx_booking_events_booking_id
    ON booking_events (booking_id);
