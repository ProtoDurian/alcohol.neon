//
//  NeonWidgetBundle.swift
//  NeonWidget
//
//  Created by Yek Khan Siang on 6/6/26.
//

import WidgetKit
import SwiftUI

@main
struct NeonWidgetBundle: WidgetBundle {
    var body: some Widget {
        NeonWidget()
        // Friend quests are on only in pichu (QUEST_WIDGET is set in the
        // pichu widget build settings): prod zinc has no quests yet.
        #if QUEST_WIDGET
        QuestWidget()
        #endif
        HabitLiveActivity()
    }
}
