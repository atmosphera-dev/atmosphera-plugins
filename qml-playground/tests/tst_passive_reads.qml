import QtQuick
import QtQuick.Controls.Basic as Basic
import QtTest
import "../editor/ValueLiterals.js" as Values

TestCase {
  id: checks
  name: "PassiveReads"

  Component {
    id: textFixture

    Text {
      width: 110
      height: 100
      wrapMode: Text.WordWrap
      text: "A sample with several lines of text. It wraps at this width."
      property int linesObserved: 0
      property bool completed: false
      onLineLaidOut: line => { linesObserved += 1; }
      Component.onCompleted: completed = true
    }
  }

  Component {
    id: comboFixture

    Basic.ComboBox {
      id: control

      property int popupCreations: 0
      model: ["One", "Two"]
      popup: Basic.Popup {
        Component.onCompleted: control.popupCreations += 1
      }
    }
  }

  function test_completedText() {
    const item = createTemporaryObject(textFixture, checks);
    verify(item.completed);
    const before = item.linesObserved;
    const facts = {native: true, nativeType: "Text"};
    for (let i = 0; i < 3; ++i) {
      for (const panel of [false, true]) {
        const data = Values.membersOf(item, "Text", Object.assign({panel}, facts));
        compare(item.linesObserved, before);
        compare(data.properties.find(row => row.name === "implicitWidth").state, "unchecked");
        compare(data.properties.find(row => row.name === "width").value, 110);
      }
    }
    compare(Values.readChain(item, ["implicitWidth"], () => ({}), facts), {state: "unchecked"});
    compare(Values.passiveRead(item, "width", facts), {state: "value", value: 110});
    compare(Values.passiveRead(item, "width", {native: true, declaredType: "Item"}), {state: "unchecked"});
    compare(Values.passiveRead(item, "width", Object.assign({lazy: ["width"]}, facts)), {state: "unchecked"});
    compare(Values.passiveRead(item, "width", Object.assign({propertyFacts: {width: {passive: false}}}, facts)), {state: "unchecked"});
    compare(item.linesObserved, before);
  }

  function test_nativeReadAllowed() {
    verify(Values.nativeReadAllowed("Item", "implicitWidth"));
    verify(Values.nativeReadAllowed("Text", "width"));
    verify(!Values.nativeReadAllowed("Text", "implicitWidth"));
    verify(!Values.nativeReadAllowed("Text", "implicitHeight"));
    verify(!Values.nativeReadAllowed("Item", "childrenRect"));
    verify(!Values.nativeReadAllowed("Rectangle", "border"));
    verify(!Values.nativeReadAllowed("ComboBox", "width"));
    verify(!Values.nativeReadAllowed("Text", "toString"));
  }

  function test_completedComboBox() {
    const control = createTemporaryObject(comboFixture, checks);
    verify(control !== null);
    compare(control.popupCreations, 0);
    const facts = {native: true, nativeType: "ComboBox"};
    for (let i = 0; i < 3; ++i) {
      for (const panel of [false, true]) {
        const data = Values.membersOf(control, "ComboBox", Object.assign({panel}, facts));
        compare(control.popupCreations, 0);
        compare(data.properties.find(row => row.name === "popup").state, "unchecked");
      }
    }
    compare(Values.readChain(control, ["popup"], () => ({}), facts), {state: "unchecked"});
    compare(control.popupCreations, 0);
  }

  function test_nativeBrand() {
    const item = createTemporaryObject(textFixture, checks);
    verify(Values.nativeBrand(item));
    compare(Values.valueTag(item, {native: true}), "[object V4QObjectWrapper]");
    const ordinaryObject = {width: 110};
    compare(Values.passiveRead(ordinaryObject, "width", {native: true, nativeType: "Item"}), {state: "unchecked"});
    let calls = 0;
    const opaque = {get width() { return ++calls; }};
    compare(Values.passiveRead(opaque, "width", {reflectionSafe: false}), {state: "unchecked"});
    compare(Values.valueTag(opaque, {reflectionSafe: false}), "");
    compare(calls, 0);
  }

  function test_opaqueValueNativeBrand() {
    let calls = 0;
    const candidate = new Proxy({}, {
      getPrototypeOf() { ++calls; return Object.prototype; },
      getOwnPropertyDescriptor() { ++calls; return undefined; },
      get() { ++calls; return undefined; }
    });
    verify(!Values.nativeBrand(candidate));
    compare(Values.valueTag(candidate, {native: true}), "");
    compare(Values.passiveRead(candidate, "width", {native: true, nativeType: "Item"}), {state: "unchecked"});
    compare(calls, 0);
  }
}
