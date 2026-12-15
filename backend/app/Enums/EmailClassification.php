<?php

namespace App\Enums;

enum EmailClassification: string
{
    case BookingConfirmation = 'booking_confirmation';
    case TicketConfirmation = 'ticket_confirmation';
    case HotelReservation = 'hotel_reservation';
    case FlightConfirmation = 'flight_confirmation';
    case TrainReservation = 'train_reservation';
    case BusReservation = 'bus_reservation';
    case EventRegistration = 'event_registration';
    case RestaurantReservation = 'restaurant_reservation';
    case Appointment = 'appointment';
    case BookingCancellation = 'booking_cancellation';
    case BookingModification = 'booking_modification';
    case RefundNotification = 'refund_notification';
    case PaymentReceipt = 'payment_receipt';
    case SubscriptionConfirmation = 'subscription_confirmation';
    case EventAnnouncement = 'event_announcement';
    case Promotional = 'promotional';
    case Other = 'other';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
