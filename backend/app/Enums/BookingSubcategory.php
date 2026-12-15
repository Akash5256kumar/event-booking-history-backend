<?php

namespace App\Enums;

enum BookingSubcategory: string
{
    case Flight = 'flight';
    case Train = 'train';
    case Bus = 'bus';
    case Cab = 'cab';
    case CarRental = 'car_rental';
    case Hotel = 'hotel';
    case Resort = 'resort';
    case Hostel = 'hostel';
    case VacationRental = 'vacation_rental';
    case Movie = 'movie';
    case Concert = 'concert';
    case Theatre = 'theatre';
    case Comedy = 'comedy';
    case Cricket = 'cricket';
    case Football = 'football';
    case OtherSports = 'other_sports';
    case Conference = 'conference';
    case Workshop = 'workshop';
    case Seminar = 'seminar';
    case Exhibition = 'exhibition';
    case CorporateEvent = 'corporate_event';
    case Restaurant = 'restaurant';
    case Appointment = 'appointment';
    case EducationalEvent = 'educational_event';
    case Streaming = 'streaming';
    case Software = 'software';
    case Membership = 'membership';
    case OtherSubscription = 'other_subscription';
    case Other = 'other';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
