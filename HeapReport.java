import org.graalvm.visualvm.lib.jfluid.heap.*;
import java.util.*;
import java.io.File;
class HeapReport {
    public static void main(String[] args) throws Exception {
        Heap heap = HeapFactory.createHeap(new File(args[0]));
        System.out.println("bytes instances class");
        heap.getAllClasses().stream().sorted(Comparator.comparingLong(JavaClass::getAllInstancesSize).reversed())
            .limit(15).forEach(c -> System.out.printf("%d %d %s%n", c.getAllInstancesSize(),c.getInstancesCount(),c.getName()));
    }
}
