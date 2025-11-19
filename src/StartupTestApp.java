import java.util.ArrayList;
import java.util.List;

/**
 * StartupTestApp is a small console application intended to measure JVM startup and
 * first-use work timing. It performs a CPU-bound prime calculation to simulate
 * initialization work and prints several timing metrics:
 * - Time until the JVM invokes main() (rough JVM startup overhead)
 * - Time until the app starts doing useful work (first computation start)
 * - Total process lifetime from process start to termination
 */
public class StartupTestApp {

    private static final long PROCESS_START_TIME_MS = System.currentTimeMillis();

    /**
     * Entry point. Measures key timing milestones and prints a small report:
     * - JVM overhead until `main()` is invoked
     * - Time until the app starts doing useful work (prime computation begins)
     * - Total process lifetime
     * The method also runs a CPU-bound prime calculation to simulate initialization work.
     *
     * @param args command-line arguments (unused)
     */
    public static void main(String[] args) {
        long mainStartTime = System.currentTimeMillis();

        System.out.println("--- Application Started ---");

        // 1. Simulate a long-running initialization task
        // We'll perform a simple prime number calculation.
        // This task is CPU-intensive but fast enough for a quick test.
        System.out.println("Initializing system... running computation.");

        long calculationStartTime = System.currentTimeMillis();
        int primeCount = findPrimes(); // Find primes up to 1,000,000
        long calculationEndTime = System.currentTimeMillis();

        System.out.println("Found " + primeCount + " primes.");
        System.out.println("Computation took: " + (calculationEndTime - calculationStartTime) + " ms");

        long endTime = System.currentTimeMillis();

        long timeToMain = mainStartTime - PROCESS_START_TIME_MS;
        long totalExecutionTime = endTime - PROCESS_START_TIME_MS;
        long actualStartupTime = calculationStartTime - PROCESS_START_TIME_MS;

        System.out.println("--- Timing Results ---");
        System.out.println("Time until main() execution:   " + timeToMain + " ms (Classic JVM overhead)");
        System.out.println("**Time to start work:** " + actualStartupTime + " ms");
        System.out.println("Total execution time:          " + totalExecutionTime + " ms");
        System.out.println("--- Application Finished ---");
    }

    /**
     * Calculates the count of prime numbers up to and including the given limit using a simple trial-division
     * approach.
     *
     * @return number of primes in range [2, limit]
     */
    private static int findPrimes() {
        List<Integer> primes = new ArrayList<>();
        for (int i = 2; i <= 100000000; i++) {
            if (isPrime(i)) {
                primes.add(i);
            }
        }
        return primes.size();
    }

    /**
     * Tests whether the given integer is a prime number using trial division.
     *
     * @param n integer to test
     * @return true if n is prime; false otherwise
     */
    private static boolean isPrime(int n) {
        if (n <= 1) return false;
        for (int i = 2; i * i <= n; i++) {
            if (n % i == 0) return false;
        }
        return true;
    }
}