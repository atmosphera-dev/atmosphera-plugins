#!/usr/bin/env python3
"""Unit tests for the fixed-source hint generator."""

import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from generate_type_hints import (
    QT_CODE_LICENCE, QT_DOCS_LICENCE, first_sentence, plain_qdoc, qt_briefs,
    cpp_block, cpp_getter_calls, cpp_mask, cpp_native_classes, native_read_table,
    qt_hint_tables, quickshell_briefs, render, shell_header_hint, write_outputs,
)


class TypeHintTests(unittest.TestCase):
    def test_native_read_table(self):
        header = '''
class Base : public QObject {
    QML_NAMED_ELEMENT(Control)
    Q_PROPERTY(int background READ background)
    Q_PROPERTY(int sizing READ sizing)
    Q_CLASSINFO("DeferredPropertyNames", "background, contentItem")
};
class Box : public Base {
    QML_NAMED_ELEMENT(ComboBox)
    Q_PROPERTY(int popup READ popup)
    Q_PROPERTY(int indicator READ indicator)
    Q_PROPERTY(int count READ count)
    Q_CLASSINFO("DeferredPropertyNames", "indicator")
    int popup() const { return helper(); }
};
struct Export {
    QML_NAMED_ELEMENT(ControlAlias)
    QML_FOREIGN(Base)
};'''
        source = '''
int Box::count() const { return 1; /* executeDeferred(); } */ }
int Box::helper() const { return d->makePopup(); }
int BoxPrivate::makePopup() { return quickBeginDeferred(); }
int Other::sizing() { return qmlExecuteDeferred(); }'''
        definitions = dict(cpp_native_classes(header))
        self.assertEqual(definitions["Box"]["bases"], ["Base"])
        self.assertEqual(definitions["Export"]["foreign"], "Base")
        self.assertEqual(list(cpp_getter_calls(source))[0], ("Box", "count", set()))
        self.assertEqual(cpp_mask('/* { */ "}"', literals=True), '           ')
        self.assertEqual(cpp_block("{ { x } y }", 0), (1, 10))
        policy = native_read_table([("fixture.h", header), ("fixture.cpp", source)])
        self.assertEqual(policy["ComboBox"], {
            "properties": ["background", "count", "indicator", "popup", "sizing"],
            "lazy": ["background", "contentItem", "indicator", "popup"],
        })
        self.assertEqual(policy["ControlAlias"], policy["Control"])

    def test_first_sentence_keeps_punctuation(self):
        self.assertEqual(first_sentence("Value!\nMore text."), "Value!")
        self.assertEqual(first_sentence("Has no period"), "Has no period")
        self.assertEqual(first_sentence("Uses Qt 6.12. Another."), "Uses Qt 6.12.")

    def test_plain_qdoc(self):
        self.assertEqual(plain_qdoc(r"An \e enabled \l{Item}{visual item} with \c {x y} and \b size."),
                         "An enabled visual item with x y and size.")

    def test_qt_briefs(self):
        source = r"""/*!
    \qmltype Item
    \inqmlmodule QtQuick
    \brief A basic
           visual QML type. More here.

    Not part of the brief.
*/
/*!
    \qmlvaluetype font
    \brief a font value with the properties of QFont.
    \inqmlmodule QtQuick
*/
/*! \qmltype NoModule
    \brief No hint.
*/"""
        self.assertEqual(dict(qt_briefs(source)), {
            "qt:QtQuick/Item": "A basic visual QML type.",
            "qt:QtQuick/font": "a font value with the properties of QFont.",
        })
        cpp, docs = qt_hint_tables([("a.cpp", source), ("b.qdoc", source),
                                    ("c.qdoc", "// SPDX-License-Identifier: MIT\n" + source)])
        self.assertEqual(cpp["qt:QtQuick/Item"]["licence"], QT_CODE_LICENCE)
        self.assertEqual(docs["qt:QtQuick/font"]["licence"], QT_DOCS_LICENCE)
        self.assertEqual(docs["qt:QtQuick/font"]["file"], "b.qdoc")

    def test_qt_brief_continues_through_inline_markup(self):
        source = r"""/*!
    \qmltype AnyOfFilter
    \inqmlmodule QtQml.Models
    \brief Matches source items when at least one
           \l{Filter}{child filter} accepts them, using
           \c enabled filters only.
    \since 6.10
    More documentation here.
*/"""
        self.assertEqual(dict(qt_briefs(source)), {
            "qt:QtQml.Models/AnyOfFilter": "Matches source items when at least one child filter accepts them, using enabled filters only.",
        })

    def test_quickshell_briefs(self):
        source = """///! System clock accessor.
/// Other details.
class SystemClock : public QObject {
    QML_ELEMENT;
};

/// Use @@SystemClock.date or @@SystemClock. More text.
class Internal final : public QObject {
    QML_NAMED_ELEMENT(ClockHelper);
};

/// Not exported.
class Helper {};
"""
        self.assertEqual(dict(quickshell_briefs(source)), {
            "quickshell:SystemClock": "System clock accessor.",
            "quickshell:ClockHelper": "Use date or SystemClock.",
        })

    def test_shell_header_hint(self):
        source = """// Copyright (C) Example
pragma Singleton
import QtQuick as Q
// Thin wrapper. Further information.
Q.QtObject {
    // First inline component.
    component WithHelp: Q.Item {}

    // Not adjacent.

    component NoHelp: Q.Item {}
}"""
        self.assertEqual(dict(shell_header_hint("Services/Example.qml", source)), {
            "shell:Example": "Thin wrapper.", "shell:WithHelp": "First inline component.",
        })

    def test_reports_each_changed_output_without_writing(self):
        with TemporaryDirectory() as directory:
            output = Path(directory)
            data = render({"qt": "v6.12.0"}, {"js:Array": {"text": "A list."}}, {})
            self.assertEqual(json.loads(data)["hints"]["js:Array"]["text"], "A list.")
            outputs = {"type_hints.json": data, "type_hints.qt-docs.json": data}
            self.assertEqual(write_outputs(output, outputs, check=False), [])
            self.assertEqual(write_outputs(output, outputs, check=True), [])
            for name in outputs:
                path = output / name
                path.write_bytes(data + b" ")
                self.assertEqual(write_outputs(output, outputs, check=True), [name])
                self.assertEqual(path.read_bytes(), data + b" ")
                path.write_bytes(data)
