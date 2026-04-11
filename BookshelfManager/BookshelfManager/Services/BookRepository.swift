import Foundation

protocol BookRepository {
    func loadAll() async throws -> [Book]
    func save(_ book: Book) async throws
    func delete(_ book: Book) async throws
    func update(_ book: Book) async throws
}
