import java.nio.file.*; import java.util.*; import java.lang.management.*;
public class Main {
  public static void main(String[] a) throws Exception {
    List<String> jvm = ManagementFactory.getRuntimeMXBean().getInputArguments();
    Files.writeString(Path.of(System.getProperty("out")), "JVM=" + String.join("|", jvm) + "\nJAR=" + String.join("|", a) + "\nCWD=" + Path.of("").toAbsolutePath() + "\n");
    // 512 KB stdout + stderr: would deadlock if the app does not drain the pipe
    String line = "x".repeat(1023);
    for (int i = 0; i < 512; i++) { System.out.println(line); System.err.println(line); }
    Files.writeString(Path.of(System.getProperty("out") + ".done"), "ok");
    // Optional: keep running like a booting AEM; record a clean shutdown via the JVM hook
    long sleep = Long.getLong("sleep", 0L);
    if (sleep > 0) {
      String out = System.getProperty("out");
      Runtime.getRuntime().addShutdownHook(new Thread(() -> {
        try { Files.writeString(Path.of(out + ".shutdownhook"), "ok"); } catch (Exception e) {}
      }));
      Thread.sleep(sleep);
    }
  }
}
