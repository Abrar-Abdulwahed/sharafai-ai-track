# Exercise 4 — Algorithm efficiency
# Return the indices of the two numbers that add up to target.
# Current solution is O(N^2). Goal: an engineered prompt that gets an O(N) solution
# with edge cases and a complexity explanation.

def two_sum(nums, target):
    for i in range(len(nums)):
        for j in range(i + 1, len(nums)):
            if nums[i] + nums[j] == target:
                return [i, j]
    return None

print(two_sum([2, 7, 11, 15], 9))  # [0, 1]
