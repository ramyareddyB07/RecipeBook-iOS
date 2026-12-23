//
//  ContentView.swift
//  My Recipe Book
//
//  Created by iMac-33 on 23/12/26.
//

//
//  ContentView.swift
//  My Recipe Book (iOS 16 or later)
//

import SwiftUI
import UIKit
import Combine

// MARK: - Theme

enum Theme {
    static let cream = Color(red: 0.985, green: 0.969, blue: 0.941)
    static let card = Color(red: 1.0, green: 0.988, blue: 0.965)
    static let orange = Color(red: 0.72, green: 0.26, blue: 0.14)
    static let peach = Color(red: 0.973, green: 0.886, blue: 0.831)
    static let ink = Color(red: 0.18, green: 0.12, blue: 0.11)
    static let muted = Color(red: 0.44, green: 0.37, blue: 0.33)
    static let border = Color(red: 0.92, green: 0.87, blue: 0.82)

    // Uses Playfair Display (the Figma font) if you add it, otherwise Apple's serif
    static func serif(_ size: CGFloat) -> Font {
        if UIFont(name: "PlayfairDisplay-Regular", size: size) != nil {
            return .custom("PlayfairDisplay-Regular", size: size)
        }
        return .system(size: size, design: .serif)
    }
}

// Small spaced capitals, e.g. TODAY'S PICK
struct Eyebrow: View {
    let text: String
    var color = Theme.orange

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .bold))
            .tracking(1.6)
            .foregroundColor(color)
    }
}

extension View {
    // Rounded background with a thin border
    func boxed(_ radius: CGFloat = 16) -> some View {
        self.background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.border, lineWidth: 1))
    }

    func bottomBar(_ selection: Binding<Int>) -> some View {
        self.safeAreaInset(edge: .bottom, spacing: 0) { BottomBar(selection: selection) }
    }
}

struct BottomBar: View {
    @Binding var selection: Int

    var body: some View {
        HStack {
            item(0, "book", "Home")
            item(1, "plus", "Add Recipe")
            item(2, "heart", "Favorites")
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Theme.cream.ignoresSafeArea())
        .overlay(alignment: .top) { Theme.border.frame(height: 1) }
    }

    private func item(_ tag: Int, _ icon: String, _ label: String) -> some View {
        Button {
            selection = tag
        } label: {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(selection == tag ? Theme.orange : Theme.muted)
                .frame(width: 64, height: 34)
                .background(selection == tag ? Theme.peach : Color.clear)
                .clipShape(Capsule())
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel(label)
    }
}

struct BackPill: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Recipes", systemImage: "chevron.left")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.orange)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .boxed(22)
        }
    }
}

// MARK: - Data model

enum RecipeCategory: String, Codable, CaseIterable, Identifiable {
    case breakfast = "Breakfast"
    case lunch = "Lunch"
    case dinner = "Dinner"
    case snacks = "Snacks"
    case desserts = "Desserts"

    var id: String { rawValue }
}

struct Recipe: Identifiable, Codable {
    let id: String
    let name: String
    let category: RecipeCategory
    let minutes: Int
    let servings: Int
    let ingredients: [String]
    let steps: [String]
    let photoTopic: String   // Wikipedia article used to find a photo
}

// MARK: - Storage

final class RecipeStore: ObservableObject {
    @Published private(set) var addedRecipes: [Recipe] = []
    @Published private(set) var favoriteIDs: Set<String> = []

    private let recipesKey = "addedRecipes"
    private let favoritesKey = "favoriteIDs"

    // Newest user recipes come first
    var allRecipes: [Recipe] { addedRecipes + Recipe.samples }

    var favorites: [Recipe] { allRecipes.filter { favoriteIDs.contains($0.id) } }

    init() {
        if let data = UserDefaults.standard.data(forKey: recipesKey),
           let saved = try? JSONDecoder().decode([Recipe].self, from: data) {
            addedRecipes = saved
        }
        favoriteIDs = Set(UserDefaults.standard.stringArray(forKey: favoritesKey) ?? [])
    }

    func add(_ recipe: Recipe) {
        addedRecipes.insert(recipe, at: 0)
        if let data = try? JSONEncoder().encode(addedRecipes) {
            UserDefaults.standard.set(data, forKey: recipesKey)
        }
    }

    func isFavorite(_ recipe: Recipe) -> Bool {
        favoriteIDs.contains(recipe.id)
    }

    func toggleFavorite(_ recipe: Recipe) {
        if favoriteIDs.contains(recipe.id) {
            favoriteIDs.remove(recipe.id)
        } else {
            favoriteIDs.insert(recipe.id)
        }
        UserDefaults.standard.set(Array(favoriteIDs), forKey: favoritesKey)
    }
}

// MARK: - Root view with bottom navigation

struct ContentView: View {
    @StateObject private var store = RecipeStore()
    @State private var selectedTab = 0
    @State private var searchText = ""
    @State private var selectedCategory: RecipeCategory?

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(selectedTab: $selectedTab,
                     searchText: $searchText,
                     selectedCategory: $selectedCategory)
                .toolbar(.hidden, for: .tabBar)
                .tag(0)

            AddRecipeView(selectedTab: $selectedTab) {
                searchText = ""
                selectedCategory = nil
                selectedTab = 0
            }
            .toolbar(.hidden, for: .tabBar)
            .tag(1)

            FavoritesView(selectedTab: $selectedTab)
                .toolbar(.hidden, for: .tabBar)
                .tag(2)
        }
        .environmentObject(store)
        .tint(Theme.orange)
        .preferredColorScheme(.light)
    }
}

// MARK: - Home screen

struct HomeView: View {
    @EnvironmentObject var store: RecipeStore
    @Binding var selectedTab: Int
    @Binding var searchText: String
    @Binding var selectedCategory: RecipeCategory?

    private var showFeatured: Bool {
        searchText.isEmpty && selectedCategory == nil
    }

    private var results: [Recipe] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.allRecipes.filter { recipe in
            (selectedCategory == nil || recipe.category == selectedCategory) &&
            (query.isEmpty || recipe.name.localizedCaseInsensitiveContains(query))
        }
    }

    private var gridRecipes: [Recipe] {
        showFeatured ? results.filter { $0.id != Recipe.samples[0].id } : results
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    searchBar
                    categoryBar

                    if showFeatured {
                        sectionTitle("From the kitchen", "Today's pick")
                        NavigationLink(value: Recipe.samples[0].id) {
                            FeaturedCard(recipe: Recipe.samples[0])
                        }
                        .buttonStyle(.plain)
                    }

                    sectionTitle(showFeatured ? "More to cook" : (selectedCategory?.rawValue ?? "Results"),
                                 String(format: "%02d recipes", gridRecipes.count))

                    if gridRecipes.isEmpty {
                        Text("No recipes found. Try another name or category.")
                            .foregroundColor(Theme.muted)
                    } else {
                        RecipeGrid(recipes: gridRecipes)
                    }
                }
                .padding(22)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.cream.ignoresSafeArea())
            .bottomBar($selectedTab)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                RecipeDetailView(recipeID: id)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "book").foregroundColor(Theme.orange)
                Eyebrow(text: "The personal cookbook")
            }
            Text("My Recipe Book")
                .font(Theme.serif(38))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("Good food, worth keeping.")
                .foregroundColor(Theme.muted)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Theme.muted)
            TextField("Search your recipes", text: $searchText)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.muted)
                }
            }
        }
        .padding(17)
        .boxed()
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                chip("All recipes", category: nil)
                ForEach(RecipeCategory.allCases) { category in
                    chip(category.rawValue, category: category)
                }
            }
            .padding(1)
        }
    }

    private func chip(_ title: String, category: RecipeCategory?) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            selectedCategory = category
        } label: {
            HStack(spacing: 6) {
                if category == nil {
                    Image(systemName: "square.grid.2x2")
                }
                Text(title)
            }
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .foregroundColor(isSelected ? .white : Theme.ink)
            .background(isSelected ? Theme.orange : Theme.card)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isSelected ? Theme.orange : Theme.border, lineWidth: 1))
        }
    }

    private func sectionTitle(_ title: String, _ note: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Theme.serif(28))
                .foregroundColor(Theme.ink)
            Spacer()
            Eyebrow(text: note)
        }
    }
}

// MARK: - Reusable cards

struct TimeLabel: View {
    let minutes: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock").foregroundColor(Theme.orange)
            Text("\(minutes) min").foregroundColor(Theme.muted)
        }
        .font(.system(size: 14))
    }
}

struct FeaturedCard: View {
    let recipe: Recipe

    var body: some View {
        VStack(spacing: 0) {
            RecipeImage(recipe: recipe)
                .frame(height: 210)

            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(recipe.name)
                        .font(Theme.serif(22))
                        .foregroundColor(Theme.ink)
                    TimeLabel(minutes: recipe.minutes)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundColor(Theme.orange)
                    .frame(width: 42, height: 42)
                    .background(Theme.peach)
                    .clipShape(Circle())
            }
            .padding(16)
        }
        .boxed(22)
        .contentShape(Rectangle())
    }
}

struct RecipeGrid: View {
    let recipes: [Recipe]

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(recipes) { recipe in
                NavigationLink(value: recipe.id) {
                    RecipeCard(recipe: recipe)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct RecipeCard: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecipeImage(recipe: recipe)
                .frame(height: 120)

            VStack(alignment: .leading, spacing: 6) {
                Text(recipe.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .frame(height: 40, alignment: .topLeading)
                TimeLabel(minutes: recipe.minutes)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .boxed(18)
        .contentShape(Rectangle())
    }
}

// MARK: - Photos (asset catalog first, then online, then placeholder)

struct RecipeImage: View {
    let recipe: Recipe
    @State private var url: URL?

    var body: some View {
        Color.clear
            .overlay { photo }
            .clipped()
            .allowsHitTesting(false)
            .task(id: recipe.id) {
                if UIImage(named: recipe.name) == nil && !recipe.photoTopic.isEmpty {
                    url = await PhotoFinder.url(for: recipe.photoTopic)
                }
            }
    }

    @ViewBuilder
    private var photo: some View {
        if let local = UIImage(named: recipe.name) {
            Image(uiImage: local)
                .resizable()
                .scaledToFill()
        } else {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholder
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Theme.orange.opacity(0.25), Theme.orange.opacity(0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "fork.knife")
                .font(.largeTitle)
                .foregroundColor(.white)
        }
    }
}

struct WikiReply: Decodable {
    struct Query: Decodable { let pages: [String: Page] }
    struct Page: Decodable { let thumbnail: Thumbnail? }
    struct Thumbnail: Decodable { let source: String }
    let query: Query
}

@MainActor
enum PhotoFinder {
    private static var cache: [String: URL] = [:]

    static func url(for topic: String) async -> URL? {
        if let saved = cache[topic] { return saved }

        var parts = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        parts.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "redirects", value: "1"),
            URLQueryItem(name: "prop", value: "pageimages"),
            URLQueryItem(name: "piprop", value: "thumbnail"),
            URLQueryItem(name: "pithumbsize", value: "960"),
            URLQueryItem(name: "titles", value: topic)
        ]
        guard let link = parts.url else { return nil }

        let response = try? await URLSession.shared.data(from: link)
        guard let data = response?.0,
              let reply = try? JSONDecoder().decode(WikiReply.self, from: data),
              let source = reply.query.pages.values.first?.thumbnail?.source,
              let result = URL(string: source) else { return nil }

        cache[topic] = result
        return result
    }
}

// MARK: - Recipe details (one screen for every recipe)

struct RecipeDetailView: View {
    @EnvironmentObject var store: RecipeStore
    @Environment(\.dismiss) private var dismiss
    let recipeID: String

    private let columns = [
        GridItem(.flexible(), alignment: .topLeading),
        GridItem(.flexible(), alignment: .topLeading)
    ]

    var body: some View {
        ScrollView {
            if let recipe = store.allRecipes.first(where: { $0.id == recipeID }) {
                VStack(alignment: .leading, spacing: 18) {
                    topRow(recipe)

                    RecipeImage(recipe: recipe)
                        .frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 22))

                    Eyebrow(text: recipe.category.rawValue)

                    Text(recipe.name)
                        .font(Theme.serif(36))

                    HStack(spacing: 24) {
                        TimeLabel(minutes: recipe.minutes)
                        HStack(spacing: 6) {
                            Image(systemName: "person.2").foregroundColor(Theme.orange)
                            Text("Serves \(recipe.servings)").foregroundColor(Theme.muted)
                        }
                        .font(.system(size: 14))
                    }

                    heading("Ingredients", "\(recipe.ingredients.count) items")
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Circle()
                                    .fill(Theme.orange)
                                    .frame(width: 6, height: 6)
                                Text(item).font(.system(size: 15))
                            }
                        }
                    }
                    .padding(18)
                    .boxed(20)

                    heading("How to make it", "\(recipe.steps.count) steps")
                    ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                        stepRow(index + 1, step)
                    }
                }
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
        }
        .background(Theme.cream.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    private func topRow(_ recipe: Recipe) -> some View {
        HStack(spacing: 12) {
            BackPill { dismiss() }
            Spacer()
            Eyebrow(text: "Recipe details", color: Theme.muted)
            Button {
                store.toggleFavorite(recipe)
            } label: {
                Image(systemName: store.isFavorite(recipe) ? "heart.fill" : "heart")
                    .foregroundColor(Theme.orange)
                    .frame(width: 42, height: 42)
                    .boxed(21)
            }
            .accessibilityLabel("Favorite")
        }
    }

    private func heading(_ title: String, _ note: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.serif(28))
            Spacer()
            Eyebrow(text: note)
        }
        .padding(.top, 6)
    }

    // Sample steps are written as "Title~Description"
    private func stepRow(_ number: Int, _ step: String) -> some View {
        let parts = step.components(separatedBy: "~")
        let title = parts.count > 1 ? parts[0] : "Step \(number)"
        let detail = parts.count > 1 ? parts[1] : step

        return HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Theme.orange)
                .frame(width: 36, height: 36)
                .background(Theme.peach)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold))
                Text(detail)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.muted)
            }
        }
    }
}

// MARK: - Add Recipe screen

struct AddRecipeView: View {
    @EnvironmentObject var store: RecipeStore
    @Binding var selectedTab: Int
    let onSave: () -> Void

    @State private var name = ""
    @State private var category = RecipeCategory.breakfast
    @State private var minutes = ""
    @State private var servings = ""
    @State private var ingredients = ""
    @State private var instructions = ""
    @FocusState private var isTyping: Bool

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (Int(minutes) ?? 0) > 0 &&
        (Int(servings) ?? 0) > 0 &&
        !lines(ingredients).isEmpty &&
        !lines(instructions).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        BackPill { selectedTab = 0 }
                        Spacer()
                        Eyebrow(text: "New recipe", color: Theme.muted)
                    }

                    Image(systemName: "pencil.line")
                        .font(.system(size: 26))
                        .foregroundColor(Theme.orange)
                        .frame(width: 62, height: 62)
                        .background(Theme.peach)
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                    Text("Add Recipe").font(Theme.serif(38))
                    Text("Save something you'd love to cook again.")
                        .foregroundColor(Theme.muted)

                    fieldTitle("Recipe name")
                    TextField("e.g. Tomato Basil Pasta", text: $name)
                        .focused($isTyping)
                        .padding(17)
                        .boxed()

                    fieldTitle("Category")
                    HStack {
                        Picker("Category", selection: $category) {
                            ForEach(RecipeCategory.allCases) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        Spacer()
                    }
                    .padding(8)
                    .boxed()

                    fieldTitle("Ingredients")
                    editor($ingredients, "e.g. 200 g spaghetti\n2 cloves garlic")

                    fieldTitle("Cooking time")
                    numberField($minutes, "clock", "e.g. 25", "minutes")

                    fieldTitle("Servings")
                    numberField($servings, "person.2", "e.g. 2", "people")

                    fieldTitle("Instructions")
                    editor($instructions, "e.g. Bring a pot of salted water to a boil.")

                    Label("Use a new line for each ingredient and step.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)

                    Button(action: save) {
                        Label("Add Recipe", systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .foregroundColor(.white)
                            .background(Theme.orange.opacity(canSave ? 1 : 0.45))
                            .cornerRadius(18)
                    }
                    .disabled(!canSave)

                    if !canSave {
                        Text("Fill in every field to save.")
                            .font(.footnote)
                            .foregroundColor(Theme.muted)
                    }
                }
                .foregroundColor(Theme.ink)
                .padding(22)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.cream.ignoresSafeArea())
            .bottomBar($selectedTab)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isTyping = false }
                }
            }
        }
    }

    private func fieldTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16, weight: .semibold))
            .padding(.top, 6)
    }

    private func numberField(_ text: Binding<String>, _ icon: String,
                             _ hint: String, _ unit: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundColor(Theme.orange)
            TextField(hint, text: text)
                .keyboardType(.numberPad)
                .focused($isTyping)
            Text(unit)
                .font(.subheadline)
                .foregroundColor(Theme.muted)
        }
        .padding(17)
        .boxed()
    }

    private func editor(_ text: Binding<String>, _ hint: String) -> some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: text)
                .focused($isTyping)
                .scrollContentBackground(.hidden)
            if text.wrappedValue.isEmpty {
                Text(hint)
                    .foregroundColor(Theme.muted.opacity(0.8))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 120)
        .padding(12)
        .boxed()
    }

    private func lines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func save() {
        store.add(Recipe(
            id: UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            minutes: Int(minutes) ?? 0,
            servings: Int(servings) ?? 1,
            ingredients: lines(ingredients),
            steps: lines(instructions),
            photoTopic: ""
        ))
        name = ""
        category = .breakfast
        minutes = ""
        servings = ""
        ingredients = ""
        instructions = ""
        isTyping = false
        onSave()
    }
}

// MARK: - Favorites screen

struct FavoritesView: View {
    @EnvironmentObject var store: RecipeStore
    @Binding var selectedTab: Int

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Eyebrow(text: "Saved for later")
                    Text("Favorites")
                        .font(Theme.serif(38))
                        .foregroundColor(Theme.ink)

                    if store.favorites.isEmpty {
                        Text("No favorites yet. Open a recipe and tap the heart.")
                            .foregroundColor(Theme.muted)
                    } else {
                        RecipeGrid(recipes: store.favorites)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .background(Theme.cream.ignoresSafeArea())
            .bottomBar($selectedTab)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                RecipeDetailView(recipeID: id)
            }
        }
    }
}

// MARK: - 20 sample recipes

extension Recipe {
    // Ingredients are separated by ";" and steps by "|"
    private static func make(_ number: Int, _ name: String, _ category: RecipeCategory,
                             _ minutes: Int, _ servings: Int, _ topic: String,
                             _ ingredients: String, _ steps: String) -> Recipe {
        Recipe(id: "sample-\(number)", name: name, category: category,
               minutes: minutes, servings: servings,
               ingredients: ingredients.components(separatedBy: ";"),
               steps: steps.components(separatedBy: "|"),
               photoTopic: topic)
    }

    static let samples: [Recipe] = [
        make(1, "Tomato Basil Pasta", .dinner, 25, 2, "Pasta al pomodoro",
             "200 g spaghetti;250 g cherry tomatoes;2 garlic cloves;1 handful basil;2 tbsp olive oil;Salt, to taste",
             "Cook the pasta~Boil in salted water until al dente. Save ½ cup of pasta water, then drain.|Make the sauce~Sauté sliced garlic in oil for 30 sec. Add tomatoes and a pinch of salt; cook 8–10 min.|Toss and serve~Toss pasta with the sauce and a splash of pasta water. Fold in torn basil."),
        make(9, "Berry Pancakes", .breakfast, 20, 2, "Pancake",
             "1 cup flour;1 tbsp sugar;2 tsp baking powder;1 egg;3/4 cup milk;1 tbsp melted butter;1 cup mixed berries",
             "Mix the dry ingredients~Mix flour, sugar and baking powder.|Make the batter~Whisk in egg, milk and butter until just combined.|Pour~Pour small rounds onto a warm greased pan.|Flip~Flip when bubbles appear and cook the other side.|Serve~Serve topped with berries."),
        make(10, "Lemon Oat Bars", .snacks, 40, 9, "Lemon bar",
             "1 cup rolled oats;1 cup flour;1/2 cup brown sugar;100 g melted butter;1 can condensed milk (400 g);1/2 cup lemon juice;1 tbsp lemon zest",
             "Prepare the tin~Heat the oven to 180°C and line a tin.|Make the crumbs~Mix oats, flour, sugar and butter into crumbs.|Press the base~Press two thirds of the crumbs into the tin.|Add the filling~Mix condensed milk, lemon juice and zest and pour over.|Bake~Scatter the remaining crumbs and bake for 25 minutes.|Chill and cut~Cool and chill before cutting."),
        make(2, "Vegetable Biryani", .lunch, 50, 4, "Biryani",
             "2 cups basmati rice;2 cups mixed vegetables;1 onion, sliced;1/2 cup yogurt;2 tbsp biryani masala;2 tbsp ghee;Mint and coriander;Salt",
             "Prepare the rice~Soak the rice for 20 minutes, then boil until 70% cooked.|Brown the onion~Fry the onion in ghee until golden.|Cook the vegetables~Add vegetables, yogurt, masala and salt and cook for 8 minutes.|Layer~Layer rice and herbs over the vegetables.|Steam~Cover and cook on low heat for 15 minutes."),
        make(3, "Masala Dosa", .breakfast, 40, 4, "Masala dosa",
             "3 cups dosa batter;4 boiled potatoes;1 onion, sliced;1 tsp mustard seeds;1/2 tsp turmeric;Curry leaves;2 green chillies;Oil and salt",
             "Temper the spices~Splutter mustard seeds and curry leaves in oil.|Cook the onion~Add onion and chillies and cook until soft.|Make the filling~Mix in turmeric, salt and mashed potatoes.|Spread the batter~Spread batter thinly on a hot pan and drizzle with oil.|Fill and fold~Cook until crisp, add the filling and fold."),
        make(4, "Idli and Sambar", .breakfast, 45, 4, "Idli",
             "3 cups idli batter;1 cup toor dal;1 cup chopped vegetables;2 tbsp sambar powder;Small lime-sized ball of tamarind;Mustard seeds and curry leaves;Salt",
             "Fill the moulds~Grease the idli moulds and fill with batter.|Steam the idlis~Steam for 12 minutes.|Cook the dal~Pressure cook the dal until soft.|Simmer the vegetables~Simmer vegetables with tamarind water, sambar powder and salt until tender.|Finish the sambar~Add dal, boil for 5 minutes and temper with mustard and curry leaves."),
        make(5, "Paneer Butter Masala", .dinner, 40, 4, "Paneer makhani",
             "250 g paneer, cubed;4 tomatoes;1 onion;10 cashews;2 tbsp butter;1 tsp ginger garlic paste;1 tsp chilli powder;1 tsp garam masala;1/4 cup cream;Salt",
             "Simmer the base~Simmer tomatoes, onion and cashews with a little water for 10 minutes.|Blend~Cool slightly and blend until smooth.|Fry the paste~Melt butter and fry the ginger garlic paste.|Cook the gravy~Add the puree and spices and simmer for 10 minutes.|Add the paneer~Stir in paneer and cream and cook for 3 minutes."),
        make(6, "Vegetable Fried Rice", .lunch, 25, 3, "Fried rice",
             "3 cups cooked, cooled rice;1 cup carrot, beans and capsicum;3 spring onions;2 garlic cloves;1 tbsp soy sauce;1 tsp vinegar;2 tbsp oil;Salt and pepper",
             "Heat the pan~Heat oil in a wide pan until very hot.|Fry the garlic~Fry the garlic for 30 seconds.|Add vegetables~Add vegetables and stir fry for 4 minutes.|Add the rice~Add rice, soy sauce, vinegar, salt and pepper.|Toss and serve~Toss on high heat for 3 minutes and top with spring onions."),
        make(7, "Chicken Biryani", .lunch, 75, 4, "Hyderabadi biryani",
             "500 g chicken;2 cups basmati rice;1 cup yogurt;2 onions, sliced;2 tbsp ginger garlic paste;2 tbsp biryani masala;3 tbsp ghee;Mint and coriander;Salt",
             "Marinate~Marinate chicken in yogurt, paste, masala and salt for 20 minutes.|Brown the onions~Fry the onions in ghee until golden.|Cook the chicken~Cook the chicken with half the onions for 15 minutes.|Boil the rice~Boil the rice until 70% cooked and drain.|Layer~Layer rice, herbs and onions over the chicken.|Steam~Cover and cook on low for 20 minutes until the chicken is cooked through."),
        make(8, "Chocolate Brownies", .desserts, 40, 9, "Chocolate brownie",
             "150 g dark chocolate;100 g butter;150 g sugar;2 eggs;75 g flour;25 g cocoa powder;Pinch of salt",
             "Prepare the tin~Heat the oven to 180°C and line a square tin.|Melt~Melt the chocolate and butter together.|Add sugar and eggs~Whisk in sugar, then the eggs.|Fold~Fold in flour, cocoa and salt.|Bake~Bake for 25 minutes and cool before cutting."),
        make(11, "French Toast", .breakfast, 15, 2, "French toast",
             "4 bread slices;2 eggs;1/2 cup milk;1 tbsp sugar;1/2 tsp cinnamon;1 tbsp butter",
             "Make the custard~Whisk eggs, milk, sugar and cinnamon.|Heat the pan~Melt butter in a pan.|Dip the bread~Dip each bread slice in the mixture.|Cook~Cook for 2 to 3 minutes per side until golden."),
        make(12, "Veg Sandwich", .snacks, 15, 2, "Vegetable sandwich",
             "4 bread slices;1 cucumber;1 tomato;1 boiled potato;2 tbsp green chutney;1 tbsp butter;Chaat masala and salt",
             "Slice~Slice the vegetables thinly.|Spread~Spread butter and chutney on the bread.|Layer~Layer the vegetables and sprinkle with masala and salt.|Serve~Close, cut and serve, or toast until golden."),
        make(13, "Margherita Pizza", .dinner, 30, 2, "Pizza Margherita",
             "1 ready pizza base;1/2 cup tomato sauce;150 g mozzarella;Fresh basil;1 tbsp olive oil;Salt",
             "Heat the oven~Heat the oven to 230°C.|Add the sauce~Spread sauce over the base.|Add the cheese~Top with torn mozzarella.|Bake~Bake for 10 to 12 minutes.|Finish~Finish with basil, olive oil and salt."),
        make(14, "Mushroom Pasta", .dinner, 30, 2, "Pasta",
             "200 g penne;200 g mushrooms, sliced;2 garlic cloves;1 tbsp butter;1/2 cup cream;1/4 cup grated cheese;Salt and pepper",
             "Boil the pasta~Boil the pasta and keep a little cooking water.|Brown the mushrooms~Fry mushrooms in butter until browned.|Add garlic~Add garlic and cook for 1 minute.|Make it creamy~Stir in cream and cheese.|Toss~Toss with pasta, loosen with cooking water and season."),
        make(15, "Aloo Paratha", .breakfast, 40, 3, "Paratha",
             "2 cups wheat flour;3 boiled potatoes;1 green chilli, chopped;1 tsp cumin;1 tsp garam masala;Coriander;Ghee and salt",
             "Make the dough~Knead the flour with water and salt into a soft dough.|Make the filling~Mash potatoes with chilli, spices and coriander.|Stuff~Roll a small circle, add filling and seal.|Roll~Roll out gently.|Cook~Cook on a hot pan with ghee until golden on both sides."),
        make(16, "Fruit Salad", .snacks, 15, 3, "Fruit salad",
             "1 apple;1 banana;1 orange;1 cup grapes;1 cup papaya;1 tbsp honey;1 tbsp lemon juice",
             "Wash~Wash all the fruit.|Chop~Cut into bite-sized pieces.|Make the dressing~Mix honey and lemon juice.|Toss and chill~Toss gently with the fruit and serve chilled."),
        make(17, "Chocolate Cake", .desserts, 55, 8, "Chocolate cake",
             "1 1/2 cups flour;1 cup sugar;1/2 cup cocoa powder;1 tsp baking soda;1 cup milk;1/2 cup oil;1 tbsp vinegar;1 tsp vanilla;Pinch of salt",
             "Heat the oven~Heat the oven to 180°C and grease a tin.|Mix dry ingredients~Sift flour, cocoa, soda and salt and add sugar.|Add wet ingredients~Whisk in milk, oil, vinegar and vanilla.|Fill the tin~Pour into the tin.|Bake~Bake for 35 minutes until a skewer comes out clean.|Cool~Cool before serving."),
        make(18, "Veg Noodles", .dinner, 25, 3, "Chow mein",
             "200 g noodles;1 cup cabbage, carrot and capsicum;1 onion, sliced;2 garlic cloves;1 tbsp soy sauce;1 tsp chilli sauce;2 tbsp oil;Salt",
             "Boil the noodles~Boil noodles, drain and toss with a little oil.|Fry the aromatics~Heat the remaining oil and fry garlic and onion.|Stir fry~Add vegetables and stir fry for 3 minutes.|Add sauces~Add noodles, sauces and salt.|Toss~Toss on high heat for 2 minutes."),
        make(19, "Mango Smoothie", .snacks, 10, 2, "Smoothie",
             "2 cups mango pieces;1 cup yogurt;1/2 cup milk;1 tbsp honey;Ice cubes",
             "Fill the blender~Add everything to a blender.|Blend~Blend until smooth.|Serve~Adjust sweetness and serve cold."),
        make(20, "Garlic Bread", .snacks, 20, 4, "Garlic bread",
             "1 baguette;50 g soft butter;3 garlic cloves, minced;1 tbsp chopped parsley;Grated cheese;Pinch of salt",
             "Heat the oven~Heat the oven to 200°C.|Make the butter~Mix butter, garlic, parsley and salt.|Spread~Slice the baguette and spread with the butter.|Add cheese~Top with cheese.|Bake~Bake for 8 to 10 minutes until crisp.")
    ]
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
