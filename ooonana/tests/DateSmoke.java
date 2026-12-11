import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Locale;
import java.util.TimeZone;

class DateSmoke {
    public static void main(String[] args) {
        Locale.setDefault(Locale.CHINA);
        Calendar c = Calendar.getInstance(TimeZone.getTimeZone("UTC"));
        c.clear();
        c.set(2026, Calendar.DECEMBER, 11, 14, 5);
        String[][] cases = {{"EEE, MMM d", "Fri, Dec 11"}, {"MMM d, HH:mm", "Dec 11, 14:05"}, {"h:mm a", "2:05 PM"}, {"HH:mm", "14:05"}};
        for (String[] row : cases) {
            SimpleDateFormat fmt = new SimpleDateFormat(row[0], Locale.US);
            fmt.setTimeZone(c.getTimeZone());
            String date = fmt.format(c.getTime());
            if (!row[1].equals(date)) throw new AssertionError(date);
            System.out.println(date);
        }
    }
}
