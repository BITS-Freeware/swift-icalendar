# RFC 5545 §3.8.5.3 recurrence examples (ground truth)

Source: RFC 5545 (iCalendar), Section 3.8.5.3 "Recurrence Rule", fetched
2026-12-01 from https://www.rfc-editor.org/rfc/rfc5545.txt. All examples
assume the Eastern United States time zone (America/New_York).

These are the canonical examples. M5 must reproduce each one. The
`==>` lines are the expected occurrences (local wall-clock dates; the
EDT/EST note is the time-zone offset, which does not change the local
date).

## Daily

1. Daily for 10 occurrences
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=DAILY;COUNT=10
   ==> Sep 2-11 (1997)

2. Daily until December 24, 1997
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=DAILY;UNTIL=19971224T000000Z
   ==> Sep 2-30; Oct 1-25 (EDT); Oct 26-31; Nov 1-30; Dec 1-23 (EST)

3. Every other day - forever
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=DAILY;INTERVAL=2
   ==> Sep 2,4,6,8...24,26,28,30; Oct 2,4,6...20,22,24 (EDT);
       Oct 26,28,30; Nov 1,3,5,7...25,27,29; Dec 1,3,... (EST)

4. Every 10 days, 5 occurrences
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=DAILY;INTERVAL=10;COUNT=5
   ==> Sep 2,12,22; Oct 2,12

5. Every day in January, for 3 years
   DTSTART;TZID=America/New_York:19980101T090000
   RRULE:FREQ=YEARLY;UNTIL=20000131T140000Z;BYMONTH=1;BYDAY=SU,MO,TU,WE,TH,FR,SA
   (or FREQ=DAILY;UNTIL=20000131T140000Z;BYMONTH=1)
   ==> Jan 1-31 of 1998, 1999, 2000

6. Weekly for 10 occurrences
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=WEEKLY;COUNT=10
   ==> Sep 2,9,16,23,30; Oct 7,14,21 (EDT); Oct 28; Nov 4 (EST)

7. Weekly until December 24, 1997
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=WEEKLY;UNTIL=19971224T000000Z
   ==> Sep 2,9,16,23,30; Oct 7,14,21 (EDT); Oct 28; Nov 4,11,18,25;
       Dec 2,9,16,23 (EST)

8. Every other week - forever
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=WEEKLY;INTERVAL=2;WKST=SU
   ==> Sep 2,16,30; Oct 14 (EDT); Oct 28; Nov 11,25; Dec 9,23 (EST);
       Jan 6,20; Feb 3,17 (1998) ...

9. Weekly on Tuesday and Thursday for five weeks
   DTSTART;TZID=America/New_York:19970902T090000
   RRULE:FREQ=WEEKLY;UNTIL=19971007T000000Z;WKST=SU;BYDAY=TU,TH
   (or FREQ=WEEKLY;COUNT=10;WKST=SU;BYDAY=TU,TH)
   ==> Sep 2,4,9,11,16,18,23,25,30; Oct 2

10. Every other week on Monday, Wednesday, and Friday until Dec 24, 1997
    DTSTART;TZID=America/New_York:19970901T090000
    RRULE:FREQ=WEEKLY;INTERVAL=2;UNTIL=19971224T000000Z;WKST=SU;BYDAY=MO,WE,FR
    ==> Sep 1,3,5,15,17,19,29; Oct 1,3,13,15,17 (EDT);
        Oct 27,29,31; Nov 10,12,14,24,26,28; Dec 8,10,12,22 (EST)

11. Every other week on Tuesday and Thursday, for 8 occurrences
    DTSTART;TZID=America/New_York:19970902T090000
    RRULE:FREQ=WEEKLY;INTERVAL=2;COUNT=8;WKST=SU;BYDAY=TU,TH
    ==> Sep 2,4,16,18,30; Oct 2,14,16

## Monthly

12. Monthly on the first Friday for 10 occurrences
    DTSTART;TZID=America/New_York:19970905T090000
    RRULE:FREQ=MONTHLY;COUNT=10;BYDAY=1FR
    ==> Sep 5; Oct 3 (EDT); Nov 7; Dec 5 (EST); Jan 2; Feb 6; Mar 6;
        Apr 3 (1998 EST); May 1; Jun 5 (1998 EDT)

13. Monthly on the first Friday until December 24, 1997
    DTSTART;TZID=America/New_York:19970905T090000
    RRULE:FREQ=MONTHLY;UNTIL=19971224T000000Z;BYDAY=1FR
    ==> Sep 5; Oct 3 (EDT); Nov 7; Dec 5 (EST)

14. Every other month on the first and last Sunday of the month, 10 occ.
    DTSTART;TZID=America/New_York:19970907T090000
    RRULE:FREQ=MONTHLY;INTERVAL=2;COUNT=10;BYDAY=1SU,-1SU
    ==> Sep 7,28 (EDT); Nov 2,30 (EST); Jan 4,25; Mar 1,29 (1998 EST);
        May 3,31 (1998 EDT)

15. Monthly on the second-to-last Monday of the month for 6 months
    DTSTART;TZID=America/New_York:19970922T090000
    RRULE:FREQ=MONTHLY;COUNT=6;BYDAY=-2MO
    ==> Sep 22; Oct 20 (EDT); Nov 17; Dec 22 (EST); Jan 19; Feb 16 (1998)

16. Monthly on the third-to-the-last day of the month, forever
    DTSTART;TZID=America/New_York:19970928T090000
    RRULE:FREQ=MONTHLY;BYMONTHDAY=-3
    ==> Sep 28 (EDT); Oct 29; Nov 28; Dec 29 (EST); Jan 29; Feb 26 (1998) ...

17. Monthly on the 2nd and 15th of the month for 10 occurrences
    DTSTART;TZID=America/New_York:19970902T090000
    RRULE:FREQ=MONTHLY;COUNT=10;BYMONTHDAY=2,15
    ==> Sep 2,15; Oct 2,15 (EDT); Nov 2,15; Dec 2,15 (EST); Jan 2,15 (1998)

18. Monthly on the first and last day of the month for 10 occurrences
    DTSTART;TZID=America/New_York:19970930T090000
    RRULE:FREQ=MONTHLY;COUNT=10;BYMONTHDAY=1,-1
    ==> Sep 30 (EDT); Oct 1 (EST); Oct 31; Nov 1,30; Dec 1,31;
        Jan 1,31; Feb 1 (1998)

19. Every 18 months on the 10th thru 15th of the month for 10 occurrences
    DTSTART;TZID=America/New_York:19970910T090000
    RRULE:FREQ=MONTHLY;INTERVAL=18;COUNT=10;BYMONTHDAY=10,11,12,13,14,15
    ==> Sep 10,11,12,13,14,15 (1997 EDT); Mar 10,11,12,13 (1999 EST)

20. Every Tuesday, every other month
    DTSTART;TZID=America/New_York:19970902T090000
    RRULE:FREQ=MONTHLY;INTERVAL=2;BYDAY=TU
    ==> Sep 2,9,16,23,30 (EDT); Nov 4,11,18,25 (EST);
        Jan 6,13,20,27; Mar 3,10,17,24,31 (1998) ...

## Yearly

21. Yearly in June and July for 10 occurrences
    DTSTART;TZID=America/New_York:19970610T090000
    RRULE:FREQ=YEARLY;COUNT=10;BYMONTH=6,7
    ==> Jun 10; Jul 10 of 1997, 1998, 1999, 2000, 2001
    (day is taken from DTSTART since no BYDAY/BYMONTHDAY/BYYEARDAY)

22. Every other year on January, February, and March for 10 occurrences
    DTSTART;TZID=America/New_York:19970310T090000
    RRULE:FREQ=YEARLY;INTERVAL=2;COUNT=10;BYMONTH=1,2,3
    ==> Mar 10 (1997 EST); Jan 10; Feb 10; Mar 10 (1999);
        Jan 10; Feb 10; Mar 10 (2001); Jan 10; Feb 10; Mar 10 (2003)

23. Every third year on the 1st, 100th, and 200th day for 10 occurrences
    DTSTART;TZID=America/New_York:19970101T090000
    RRULE:FREQ=YEARLY;INTERVAL=3;COUNT=10;BYYEARDAY=1,100,200
    ==> Jan 1 (1997 EST); Apr 10; Jul 19 (1997 EDT); Jan 1 (2000 EST);
        Apr 9; Jul 18 (2000 EDT); Jan 1 (2003 EST); Apr 10; Jul 19 (2003 EDT);
        Jan 1 (2006 EST)

24. Every 20th Monday of the year, forever
    DTSTART;TZID=America/New_York:19970519T090000
    RRULE:FREQ=YEARLY;BYDAY=20MO
    ==> May 19 (1997); May 18 (1998); May 17 (1999) ...

25. Monday of week number 20 (default week start Monday), forever
    DTSTART;TZID=America/New_York:19970512T090000
    RRULE:FREQ=YEARLY;BYWEEKNO=20;BYDAY=MO
    ==> May 12 (1997); May 11 (1998); May 17 (1999) ...

26. Every Thursday in March, forever
    DTSTART;TZID=America/New_York:19970313T090000
    RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=TH
    ==> Mar 13,20,27 (1997 EST); Mar 5,12,19,26 (1998 EST);
        Mar 4,11,18,25 (1999 EST) ...

27. Every Thursday, but only during June, July, and August, forever
    DTSTART;TZID=America/New_York:19970605T090000
    RRULE:FREQ=YEARLY;BYDAY=TH;BYMONTH=6,7,8
    ==> Jun 5,12,19,26; Jul 3,10,17,24,31; Aug 7,14,21,28 (1997 EDT);
        Jun 4,11,18,25; Jul 2,9,16,23,30; Aug 6,13,20,27 (1998 EDT); ...

28. Every Friday the 13th, forever
    DTSTART;TZID=America/New_York:19970902T090000
    EXDATE;TZID=America/New_York:19970902T090000
    RRULE:FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13
    ==> Feb 13; Mar 13; Nov 13 (1998 EST); Aug 13 (1999 EDT);
        Oct 13 (2000 EDT) ...
    (note: AND of BYDAY=FR and BYMONTHDAY=13 here — both must hold)

29. The first Saturday that follows the first Sunday of the month, forever
    DTSTART;TZID=America/New_York:19970913T090000
    RRULE:FREQ=MONTHLY;BYDAY=SA;BYMONTHDAY=7,8,9,10,11,12,13
    ==> Sep 13 (1997 EDT); Oct 11 (EST); Nov 8; Dec 13 (EST);
        Jan 10; Feb 7; Mar 7 (1998 EST); Apr 11; May 9; Jun 13 (1998 EDT) ...

30. Every 4 years, the first Tuesday after a Monday in November (Election day)
    DTSTART;TZID=America/New_York:19961105T090000
    RRULE:FREQ=YEARLY;INTERVAL=4;BYMONTH=11;BYDAY=TU;BYMONTHDAY=2,3,4,5,6,7,8
    ==> Nov 5 (1996 EST); Nov 7 (2000 EST); Nov 2 (2004 EST) ...

31. The third instance into the month of one of Tue/Wed/Thu, next 3 months
    DTSTART;TZID=America/New_York:19970904T090000
    RRULE:FREQ=MONTHLY;COUNT=3;BYDAY=TU,WE,TH;BYSETPOS=3
    ==> Sep 4; Oct 8; Nov 5 (1997)

## Sub-daily (from RFC 5545 §3.8.5.3, second half)

32. Every 10 minutes for 6 occurrences
    DTSTART:19980101T090000Z
    RRULE:FREQ=MINUTELY;INTERVAL=10;COUNT=6
    ==> 09:00,09:10,09:20,09:30,09:40,09:50 (1998-01-01 UTC)

33. Every 15 minutes for 6 occurrences (BYMINUTE)
    DTSTART:19980101T090000Z
    RRULE:FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYMINUTE=0,15,30,45
    ==> 09:00,09:15,09:30,09:45,10:00,10:15 (1998-01-01 UTC)

34. Every 15 minutes for 6 occurrences (BYHOUR+BYMINUTE)
    DTSTART:19980101T100000Z
    RRULE:FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYHOUR=10;BYMINUTE=0,15,30,45
    ==> 10:00,10:15,10:30,10:45,11:00,11:15 (1998-01-01 UTC)

35. Every 15 minutes for 6 occurrences (BYHOUR range)
    DTSTART:19980101T100000Z
    RRULE:FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYHOUR=10,11;BYMINUTE=0,15,30,45
    ==> 10:00,10:15,10:30,10:45,11:00,11:15 (1998-01-01 UTC)

## Combination rules (RFC 5545 §3.8.5.3, normative)

- After FREQ and INTERVAL, the BY* parts are applied to the current set of
  occurrences IN THIS ORDER: BYMONTH, BYWEEKNO, BYYEARDAY, BYMONTHDAY,
  BYDAY, BYHOUR, BYMINUTE, BYSECOND, BYSETPOS; then COUNT and UNTIL.
- A BY* part for a period >= the FREQ period LIMITS the set; a BY* part
  for a period < the FREQ period EXPANDS the set. (See the table in the
  RFC; e.g. BYMONTH limits DAILY but expands YEARLY.)
- Multiple values within one BY* part are combined with logical OR.
- Different BY* parts are combined with logical AND (sequential limiting).
  In particular, when BOTH BYMONTHDAY and BYDAY are present they are ANDed
  (example 28, "Friday the 13th" = BYDAY=FR AND BYMONTHDAY=13). There is
  no OR exception in RFC 5545.
- BYDAY special behavior (RFC table notes):
  - Note 1 (MONTHLY): BYDAY limits if BYMONTHDAY is present; otherwise it
    is a special expand for MONTHLY (nth weekday of the month).
  - Note 2 (YEARLY): BYDAY limits if BYYEARDAY or BYMONTHDAY is present;
    otherwise special expand (with BYWEEKNO / BYMONTH / plain YEARLY).
- Invalid dates (e.g. Feb 30) and nonexistent local times MUST be ignored
  and MUST NOT count toward COUNT.
- Components not specified by any BY* part are taken from DTSTART.
