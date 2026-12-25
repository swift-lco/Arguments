import Darwin
import Testing

@main
enum ArgumentTestingMain {
    static func main() async {
        await TestCLI.run(ArgumentTestSuite.suite)
    }
}
