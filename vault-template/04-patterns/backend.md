# Backend Patterns

## Drizzle query with error handling

When to use: any database read in a server action or API route.

```ts
import { db } from "@/lib/db"
import { users } from "@/lib/db/schema"
import { eq } from "drizzle-orm"

export async function getUser(id: string) {
  const user = await db.query.users.findFirst({
    where: eq(users.id, id),
  })

  if (!user) {
    throw new Error(`User ${id} not found`)
  }

  return user
}
```

Rule: use `.findFirst()` not `.findMany()[0]`. Throw on not found, don't return null silently.

#drizzle #database #queries

## tRPC router pattern

When to use: internal API between Next.js client and server.

```ts
export const userRouter = router({
  getById: protectedProcedure
    .input(z.object({ id: z.string().uuid() }))
    .query(async ({ ctx, input }) => {
      return ctx.db.query.users.findFirst({
        where: eq(users.id, input.id),
      })
    }),

  update: protectedProcedure
    .input(updateUserSchema)
    .mutation(async ({ ctx, input }) => {
      await ctx.db.update(users).set(input).where(eq(users.id, ctx.user.id))
    }),
})
```

Rule: always validate input with Zod. Use protectedProcedure for authenticated routes.

#trpc #api #zod

## Server action with revalidation

```ts
"use server"

import { revalidatePath } from "next/cache"

export async function createPost(formData: FormData) {
  const title = formData.get("title") as string

  const validated = createPostSchema.safeParse({ title })
  if (!validated.success) {
    return { error: validated.error.flatten().fieldErrors }
  }

  await db.insert(posts).values({ title: validated.data.title })
  revalidatePath("/posts")
}
```

Rule: validate in the action, not the component. Return errors, don't throw.

#server-actions #nextjs #validation
