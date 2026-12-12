import QtQuick
import QtTest
import "../Preview.js" as Preview

TestCase {
  name: "PlaygroundAlways"

  function test_resolve() {
    const value = {name: "value"};
    let calls = 0, resolved, rejected;
    Preview.always(Promise.resolve(value), () => { ++calls; })
      .then(result => { resolved = result; }, error => { rejected = error; });
    tryVerify(() => resolved !== undefined || rejected !== undefined);
    verify(resolved === value);
    compare(calls, 1);
  }

  function test_reject() {
    const error = new Error("rejected");
    let calls = 0, fulfilled = false, rejected;
    Preview.always(Promise.reject(error), () => { ++calls; })
      .then(() => { fulfilled = true; }, reason => { rejected = reason; });
    tryVerify(() => fulfilled || rejected !== undefined);
    verify(rejected === error);
    compare(calls, 1);
  }
}
