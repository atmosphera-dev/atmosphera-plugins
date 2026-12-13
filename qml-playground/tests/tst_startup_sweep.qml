import QtQuick
import QtTest
import "../Repository.js" as Repository

TestCase {
  name: "PlaygroundStartupSweep"

  function test_gitRefusalWarnsAndContinues() {
    const data = "/playground data";
    const first = data + "/preview/clock-123abc/1-0123456789ab";
    const second = data + "/preview/clock-123abc/2-0123456789ab";
    const inventory = "worktree " + first + "\0detached\0\0worktree " + second + "\0detached\0\0";
    const commands = [];
    function run(argv) {
      compare(argv[0], "git");
      const args = argv.slice(argv.indexOf("--git-dir=" + data + "/repo.git") + 1);
      commands.push(args);
      if (args[1] === "list")
        return Promise.resolve({text: inventory});
      return args[3] === first ? Promise.reject(new Error("invalid gitfile")) : Promise.resolve({});
    }
    function fs(argv, input) {
      compare(argv, ["sweep-staged-roots", data]);
      compare(JSON.parse(input), inventory);
      return Promise.resolve({text: JSON.stringify([2, [first, second]])});
    }
    const repo = Repository.open(run, fs, data);
    let result, failure;
    ignoreWarning("QML Playground startup sweep: " + first + ": invalid gitfile");
    repo.sweepStagedRoots().then(count => { result = count; }, error => { failure = String(error); });
    tryVerify(() => result !== undefined || failure !== undefined);
    compare(failure, undefined);
    compare(result, 3);
    compare(commands, [["worktree", "list", "--porcelain", "-z"], ["worktree", "remove", "--force", first],
      ["worktree", "remove", "--force", second]]);
  }
}
