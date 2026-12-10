import QtQuick
import QtTest
import "." as Fixture
import "../editor/ValueLiterals.js" as Values

TestCase {
  id: checks
  name: "InlineType"
  property int callbacks: 0

  Fixture.InlineTypeFixture { id: model }

  QtObject {
    id: slot
    property Fixture.InlineTypeFixture.Values candidate: null
  }

  QtObject {
    id: lookalike
    readonly property color mPrimary: "#a8c7fa"
    function toString() { ++checks.callbacks; return "Values"; }
  }

  function test_matchesInlineType() {
    const opaque = new Proxy({}, {
      get() { ++checks.callbacks; },
      getPrototypeOf() { ++checks.callbacks; return null; },
      ownKeys() { ++checks.callbacks; return []; },
      getOwnPropertyDescriptor() { ++checks.callbacks; }
    });
    for (let refresh = 0; refresh < 3; ++refresh) {
      verify(Values.matchesInlineType(model.values, slot));
      compare(slot.candidate, null);
      verify(!Values.matchesInlineType(lookalike, slot));
      compare(slot.candidate, null);
      verify(!Values.matchesInlineType(opaque, slot));
      verify(!Values.matchesInlineType(null, slot));
      compare(slot.candidate, null);
    }
    compare(callbacks, 0);
  }
}
