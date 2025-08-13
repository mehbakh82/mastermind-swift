import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct GuessRequest: Codable {
    let game_id: String
    let guess: String
}

struct GuessResponse: Codable {
    let black: Int
    let white: Int
}

struct CreateGameResponse: Codable {
    let game_id: String
}

struct APIError: Codable, Error {
    let error: String
}

class APIService {
    private let baseURL = "https://mastermind.darkube.app"
    private let session = URLSession.shared
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    func createNewGame() async throws -> String {
        guard let url = URL(string: "\(baseURL)/game") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        print("Creating a new game...")
        
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let apiError = try? decoder.decode(APIError.self, from: data)
            throw apiError ?? URLError(.badServerResponse)
        }

        let gameResponse = try decoder.decode(CreateGameResponse.self, from: data)
        return gameResponse.game_id
    }

    func submitGuess(gameId: String, guess: String) async throws -> GuessResponse {
        guard let url = URL(string: "\(baseURL)/guess") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let guessRequest = GuessRequest(game_id: gameId, guess: guess)
        request.httpBody = try encoder.encode(guessRequest)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let apiError = try? decoder.decode(APIError.self, from: data)
            throw apiError ?? URLError(.badServerResponse)
        }

        return try decoder.decode(GuessResponse.self, from: data)
    }
}

class MastermindGame {
    private let apiService = APIService()
    private var gameId: String?

    func play() async {
        print("--- Welcome to Mastermind! ---")
        print("You need to guess a secret 4-digit code. Each digit is a number between 1 and 6.")
        print("After each guess, you'll get feedback:")
        print("  B (Black peg): Correct digit in the correct position.")
        print("  W (White peg): Correct digit in the wrong position.")
        print("Type 'exit' at any time to quit the game.")
        print("-----------------------------------------")

        var wantsToPlay = true
        while wantsToPlay {
            do {
                gameId = try await apiService.createNewGame()
                print("\nNew game created successfully!")
                print("Starting round...")
                
                let userDidExit = try await gameLoop()
                
                if userDidExit {
                    wantsToPlay = false
                    continue
                }

            } catch {
                print("Error starting the game: \(error.localizedDescription)")
            }

            print("\nDo you want to play again? (yes/no)")
            while true {
                if let answer = readLine()?.lowercased() {
                    if ["yes", "y"].contains(answer) {
                        wantsToPlay = true
                        break 
                    } else if ["no", "n"].contains(answer) {
                        wantsToPlay = false
                        break
                    } else {
                        print("Invalid input. Please enter 'yes' or 'no'.")
                    }
                }
            }
        }
        
        print("\nThanks for playing. Goodbye!")
    }

    private func gameLoop() async throws -> Bool {
        guard let gameId = self.gameId else {
            print("Internal error: Game ID is missing.")
            return true
        }

        var attempts = 0
        while true {
            attempts += 1
            print("\n--- Attempt #\(attempts) ---")
            print("Please enter your guess (a 4-digit number, digits 1-6):")
            
            guard let input = readLine() else {
                continue
            }

            if input.lowercased() == "exit" {
                return true
            }

            guard isValid(guess: input) else {
                print("Invalid input. Please enter a 4-digit number where each digit is between 1 and 6.")
                continue
            }

            do {
                let response = try await apiService.submitGuess(gameId: gameId, guess: input)
                print("Your guess result: \(response.black)B \(response.white)W")

                if response.black == 4 {
                    print("\nCongratulations! You won!")
                    print("You found the code in \(attempts) attempts.")
                    return false
                }
            } catch let error as APIError {
                print("Server error: \(error.error)")
            } catch {
                print("An unexpected network error occurred: \(error.localizedDescription)")
            }
        }
    }

    private func isValid(guess: String) -> Bool {
        guard guess.count == 4 else { return false }
        
        for char in guess {
            guard let digit = Int(String(char)), (1...6).contains(digit) else {
                return false
            }
        }
        
        return true
    }
}

let game = MastermindGame()
let semaphore = DispatchSemaphore(value: 0)

Task {
    await game.play()
    semaphore.signal()
}

semaphore.wait()